-- Puck Pro v3.7.9 for Umbrella API v2.0
-- Menu path: Heroes -> Hero List -> Puck Pro
-- Pro Safe/Damage Combo (with Post-Jaunt Wind Waker/Eul), Fountain-Jaunt Refill, Priority Item Engine, 0-Tick Dodger & Escape Engine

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
		pkp_group_combo = "Combo",
		pkp_group_items = "Items & Priority",
		pkp_group_escape = "Escape & Mobility",
		pkp_group_coil = "Auto Dream Coil",
		pkp_group_dodge = "Auto Phase Shift (Dodger)",
		pkp_group_interrupt = "Auto Interrupt & Killsteal",
		pkp_group_orb = "Orb & Blink Helper",
		pkp_group_visuals = "World Visuals",
		pkp_group_target = "Target Selection",
		pkp_group_hitrun = "Hit and Run",
		pkp_group_units = "Unit Controller",
		pkp_group_hud_ind = "Item Indicators",
		pkp_group_update = "Auto Update",

		-- Auto Update
		pkp_upd_mode = "Mode",
		pkp_upd_mode_tip = "Ask: shows a compact card with changelog and choice. Auto: installs silently in main menu. Off: manual check only.",
		pkp_upd_m_ask = "Ask me",
		pkp_upd_m_auto = "Auto",
		pkp_upd_m_off = "Off",
		pkp_upd_status_lbl = "v3.7.9",
		pkp_upd_check = "Check / Update",
		pkp_upd_check_tip = "Check GitHub for a newer version and open the update card if available.",
		pkp_upd_changelog = "What's New",
		pkp_upd_changelog_tip = "Open a compact summary of changes for the current or available version.",
		pkp_upd_reload = "Reload Scripts",
		pkp_upd_reload_tip = "Reload Umbrella scripts now to apply the downloaded update.",
		pkp_upd_st_idle = "%s (latest)",
		pkp_upd_st_checking = "%s (checking...)",
		pkp_upd_st_downloading = "Downloading %s...",
		pkp_upd_st_avail = "Available: %s",
		pkp_upd_st_ready = "Installed %s (reload)",
		pkp_upd_st_err = "%s (no response)",
		pkp_upd_st_nowrite = "%s (write error)",
		pkp_upd_st_off = "%s (auto off)",
		pkp_upd_st_dup = "%s (duplicates: %d)",
		pkp_upd_card_title = "Puck Pro",
		pkp_upd_card_sub_avail = "Update available",
		pkp_upd_card_sub_done = "Updated",
		pkp_upd_card_sub_cur = "What's new",
		pkp_upd_card_dl = "Downloading update...",
		pkp_upd_card_ready = "Update installed. Reload scripts to apply.",
		pkp_upd_card_fallback = "Stability fixes and small improvements.",
		pkp_upd_btn_update = "Update",
		pkp_upd_btn_later = "Later",
		pkp_upd_btn_skip = "Skip",
		pkp_upd_btn_reload = "Reload now",
		pkp_upd_btn_ok = "Got it",
		pkp_upd_toast_ready = "[Puck Pro] Updated to %s! Reloading...",
		pkp_upd_toast_avail = "[Puck Pro] New version %s is available",
		pkp_upd_toast_latest = "[Puck Pro] Already on the latest version (%s)",
		pkp_upd_toast_dedup = "[Puck Pro] Removed %d duplicate copy(ies), kept puck_pro.lua.",
		pkp_upd_toast_dedup_lock = "[Puck Pro] Found %d duplicate script file(s) in scripts/ that could not be removed automatically. Delete extra puck_pro*.lua files manually.",

		-- Main / Combo
		pkp_enable = "Enable",
		pkp_enable_tip = "Master switch for Puck Pro.",
		pkp_gear_core = "Timing & Safety",
		pkp_debug = "Debug Log",
		pkp_debug_tip = "Write detailed combo, item, dodge, and escape traces to debug.log.",
		pkp_manual_pause = "Manual Cast Auto-Pause",
		pkp_manual_pause_tip = "Pause passive auto-features after your manual spell/item cast.",
		pkp_shield_smart = "Smart Shield / Lotus / BKB",
		pkp_shield_smart_tip = "Skip targeted items into active Lotus Orb, Mirror Shield, Counterspell, or BKB.",
		pkp_umbrella_synergy = "Humanizer Queue Synergy",
		pkp_umbrella_synergy_tip = "Respect Humanizer order queue depth so combo stays fast without flooding.",
		pkp_keep_phase = "Protect Active Phase Shift",
		pkp_keep_phase_tip = "Avoid breaking an active Phase Shift with passive actions (Combo/Escape overrides safely when needed).",

		pkp_combo_key = "Combo Key",
		pkp_combo_key_tip = "Hold to run instant initiation & burst combo on the locked target.",
		pkp_bind_combo = "Puck Pro: Combo",

		pkp_coil_key = "Dream Coil Combo Key",
		pkp_coil_key_tip = "Hold: Blink + optimal Dream Coil + Waning Rift, then seamlessly continues into the unified Pro Combo.",
		pkp_bind_coil = "Puck Pro: Dream Coil Combo",
		pkp_poke_key = "Harass Without Ult (Poke Combo)",
		pkp_poke_key_tip = "Full-send Poke Combo! Dumps ALL enabled offensive spells and items (including Ethereal Blade and active offensive neutral items) EXCEPT Dream Coil (ult), Refresher Orb, and channeling items like Meteor Hammer / Starforge.",
		pkp_bind_poke = "Puck Pro: Harass Without Ult",
		pkp_coil_cursor_lock = "Dream Coil Key: Aim at Cursor Target",
		pkp_coil_cursor_lock_tip = "When holding the Dream Coil Combo key, force Dream Coil to catch the enemy hero closest to your mouse cursor (still catching nearby allies around them) instead of jumping to another group.",
		pkp_builtin_warn = "DISABLE BUILT-IN PUCK SCRIPT!",
		pkp_builtin_warn_sub = "Turn off default Puck: Heroes -> Hero List -> Puck -> Main Settings -> Enable",
		pkp_pos_threat_blink = "Threat-Aware Blink Landing",
		pkp_pos_threat_blink_tip = "Evaluates 12 landing spots around the target and avoids enemy clusters, melee disablers, enemy towers, and ground AoE hazards (Macropyre, Acid Spray, Static Storm, Arena).",
		pkp_pos_hg_fog = "High Ground & Fog / Tree Abuse",
		pkp_pos_hg_fog_tip = "Prioritizes elevated High Ground and tree-line / fog pockets when choosing Blink, Back-Hop Waning Rift, and Wind Waker glide spots.",
		pkp_pos_anti_cluster_rift = "Anti-Cluster Back-Hop Rift & Flank",
		pkp_pos_anti_cluster_rift_tip = "Scores all nearby enemies within 1000u so Waning Rift Back-Hop and flank repositions jump into an empty safe sector rather than another enemy.",
		pkp_pos_threat_spacing = "Adaptive Threat Spacing",
		pkp_pos_threat_spacing_tip = "Maintains >=460u spacing against ready melee disablers (Axe, Magnus, Slardar, Centaur, LC, etc.) while closing in on Drow Ranger (<330u) and Sniper.",
		pkp_pre_phase_facing = "Pre-Phase Shift Facing Turn",
		pkp_pre_phase_facing_tip = "Turns Puck toward a safe flank right before entering Phase Shift so Zero-Turn Facing Blink exits in 0.00s along the optimal angle.",
		pkp_triangle_kite = "Triangle Reposition",
		pkp_triangle_kite_tip = "Rotates flank Blink, Curved Orb, and Wind Waker axes by ~120 deg in prolonged fights so enemies cannot corner Puck.",
		pkp_off_target_control = "Off-Target Split Control",
		pkp_off_target_control_tip = "Automatically casts Hex / Orchid / Bloodthorn on nearby enemy savers (Dazzle, Oracle, Shadow Demon, Abaddon) or counter-initiators without stopping burst on your main target.",
		pkp_flank_refresher = "Safe Flank Refresher",
		pkp_flank_refresher_tip = "Repositions to a safe flank via Ethereal Jaunt or Blink before using Refresher Orb (casts in place immediately when 2+ heroes are caught in Dream Coil).",
		pkp_reengage_timer = "BKB / Aegis / Reincarnation Timer",
		pkp_reengage_timer_tip = "Kites at optimal flank distance during enemy BKB, Aegis, or Wraith King Reincarnation and fires Dream Coil + Waning Rift on frame 0 as it ends.",

		pkp_gear_elusive = "Pro Combo Settings (Damage & Safe)",
		pkp_elusive_phase_stall = "Scepter Coil: Phase Shift Before Cyclone",
		pkp_elusive_phase_stall_tip = "In Auto Usage, chain Phase Shift before self-casting Wind Waker / Eul while Aghanim's Scepter Dream Coil is active.",
		pkp_elusive_auto_exit = "Auto Reposition (Jaunt / Blink)",
		pkp_elusive_auto_exit_tip = "Automatically Ethereal Jaunt onto your curved Orb or reposition-Blink to keep safe combat distance.",
		pkp_elusive_exit_hp = "Emergency Save HP% (0% = Off)",
		pkp_elusive_exit_hp_tip = "Trigger immediate emergency save (Orb / Jaunt / Blink / Fallen Sky / Wind Waker) whenever HP drops below this threshold. Set 0% to disable emergency fleeing in Combo.",
		pkp_elusive_use_windwaker = "Wind Waker / Eul After Ethereal Jaunt",
		pkp_elusive_use_windwaker_tip = "Automatically self-cast Wind Waker (gliding to a safe flank) or Eul right after Ethereal Jaunt in the main combo (and during Scepter Coil if no Orb is flying).",
		pkp_full_dmg_eblade_first = "Ethereal Before Spells",
		pkp_full_dmg_eblade_first_tip = "Cast Ethereal Blade right after Hex/Silence so Dream Coil, Waning Rift, Illusory Orb, and Dagon all get maximum magic amp.",
		pkp_scepter_coil_first = "Aghanim's Scepter Coil-First Priority",
		pkp_scepter_coil_first_tip = "Cast Dream Coil before Waning Rift with Aghanim's Scepter so Coil starts rapid-firing immediately.",
		pkp_scepter_block_eblade = "Hold Ethereal Blade During Scepter Coil",
		pkp_scepter_block_eblade_tip = "Skip Ethereal Blade while Scepter Coil is firing (unless magic burst kills) so physical Coil attacks aren't blocked.",
		pkp_safe_rift_hop = "Waning Rift Back-Hop",
		pkp_safe_rift_hop_tip = "Dash Waning Rift backward/sideways away from the enemy while keeping the target inside AoE.",

		pkp_combo_abilities = "Combo Abilities",
		pkp_combo_abilities_tip = "Choose which Puck spells are used automatically in Combo.",

		pkp_coil_min_combo = "Min Enemies for Combo Coil",
		pkp_coil_min_combo_tip = "Minimum enemy heroes to cast Dream Coil during Combo.",
		pkp_aoe_cluster = "Multi-Target AoE Aim",
		pkp_aoe_cluster_tip = "Slightly shift Dream Coil and Waning Rift centers toward nearby enemies while keeping locked target hit.",
		pkp_jaunt_chase = "Auto Jaunt to Chase",
		pkp_jaunt_chase_tip = "Automatically Ethereal Jaunt onto an offensive Orb when it reaches the target.",
		pkp_fog_combo_time = "Continue AoE in Fog",
		pkp_fog_combo_time_tip = "Seconds to continue casting AoE spells onto last seen position if target steps into fog.",

		-- Items (invoker_pro.lua parity)
		pkp_items_enable = "Item Usage & Conditions",
		pkp_items_enable_tip = "Full item priority & condition engine modeled on Invoker Pro.",
		pkp_gear_items = "Item Conditions",
		pkp_bkb_enemies = "BKB Min Enemies",
		pkp_bkb_enemies_tip = "Minimum nearby enemy heroes to trigger BKB during combo.",
		pkp_bkb_hp = "BKB / Save HP Threshold",
		pkp_bkb_hp_tip = "HP% threshold to trigger BKB, Glimmer, Ghost, Bloodstone, Blade Mail, Pipe, Crimson, Manta.",
		pkp_self_items_outside = "Auto Defensive Items Outside Combo",
		pkp_self_items_outside_tip = "Trigger enabled Defensive/Self items automatically when low HP, silenced, or rooted even while not holding Combo.",
		pkp_hex_no_overlap = "Don't Overlap Hard Control",
		pkp_hex_no_overlap_tip = "Avoid casting Hex/Abyssal while target already has >0.35s stun/hex remaining.",
		pkp_root_in_hex = "Allow Root Inside Hex",
		pkp_root_in_hex_tip = "Allow Rod of Atos / Gleipnir while target is already Hexed.",
		pkp_mhammer_ctrl = "Meteor Hammer Under Control Only",
		pkp_mhammer_ctrl_tip = "Only channel Meteor Hammer / Starforge when target is stunned, hexed, rooted, or cycloned.",
		pkp_refresher_min_cd = "Refresher Min Spells on CD",
		pkp_refresher_min_cd_tip = "Minimum key abilities/items (Coil, Rift, Hex, Orb) on cooldown before using Refresher.",
		pkp_blink_mode = "Blink Mode",
		pkp_blink_mode_tip = "Off = manual Blink; Initiate = Blink in on combo start; Smart = Blink when out of spell/item range.",
		pkp_blink_off = "Off",
		pkp_blink_init = "Initiate",
		pkp_blink_smart = "Smart",
		pkp_blink_safe_dist = "Blink Offset Distance",
		pkp_blink_safe_dist_tip = "Keep this distance from target when blinking in (0 = directly on target).",

		pkp_off_items = "Offensive Items",
		pkp_off_items_tip = "Drag to set exact cast priority in Combo (syncs with HUD On/Off badges).",
		pkp_self_items = "Defensive / Self Items",
		pkp_self_items_tip = "Self-cast survival & buff items in Combo (syncs with HUD On/Off badges).",
		pkp_linkens = "Linken's Sphere Breaker",
		pkp_linkens_tip = "Drag to set priority for popping enemy Linken's before Hex/Orchid/Dagon/Ethereal.",
		pkp_neutrals_enable = "Neutral Items",
		pkp_neutrals_enable_tip = "Use offensive and defensive neutral items automatically (including out-of-combo saves).",
		pkp_gear_neutrals = "Neutral Conditions",
		pkp_neutral_save_hp = "Defensive Neutral HP%",
		pkp_fallen_sky_ctrl = "Fallen Sky Under Control Only",
		pkp_fallen_sky_ctrl_tip = "Cast Fallen Sky only while target is disabled or landing from cyclone.",
		pkp_neutral_off = "Offensive Neutrals",
		pkp_neutral_def = "Defensive Neutrals",

		-- Escape & Mobility
		pkp_escape_key = "Escape Combo Key",
		pkp_escape_key_tip = "Hold for Smart Escape Planner: frame-0 dynamic skill & item escape combos (Cliff/Threat-Aware Blink, Orb -> Phase Shift -> Safe Jaunt, Blink-CD Phase Bridge, Wind Waker CD Bridge, Waning Rift Silence/Cliff Hop, Dispel & Stealth).",
		pkp_bind_escape = "Puck Pro: Escape",
		pkp_fountain_jaunt_key = "Fountain-Jaunt (TP + Orb Refill)",
		pkp_fountain_jaunt_key_tip = "Press once: throws Illusory Orb toward your fountain (wide Curveball arc for max duration), TPs to fountain, drinks Bottle while refilling, and auto-casts Ethereal Jaunt back with full HP/MP & Bottle!",
		pkp_bind_fountain_jaunt = "Puck Pro: Fountain-Jaunt",
		pkp_escape_dir = "Escape Direction",
		pkp_escape_dir_tip = "Direction for Escape Illusory Orb, Blink, Fallen Sky, and Force Staff.",
		pkp_dir_fountain = "Toward Fountain",
		pkp_dir_cursor = "Toward Cursor",
		pkp_dir_away = "Away From Enemies",
		pkp_escape_items = "Escape Items",
		pkp_escape_items_tip = "Core Puck escape items (Fallen Sky, Wind Waker, Eul, Caduceus, Force Staff, Hurricane Pike, Manta, Disperser, Lotus, Glimmer, Silver Edge, Shadow Blade, Crella's Crozier, Ghost, Ethereal Blade, BKB, Minotaur Horn). Drag to prioritize.",
		pkp_escape_phase_blink = "Instant Phase-Shift Blink",
		pkp_escape_phase_blink_tip = "Automatically Blink out of Phase Shift the moment Blink Dagger is ready.",
		pkp_escape_facing_blink = "Zero-Turn Facing Blink",
		pkp_escape_facing_blink_tip = "Blink strictly in Puck's current facing direction from Phase Shift when enemies are close (0.00s turn).",
		pkp_escape_auto_jaunt = "Auto Jaunt Before Orb Expires",
		pkp_escape_auto_jaunt_tip = "Automatically press Ethereal Jaunt right before an Escape Orb expires.",

		-- Auto Usage
		pkp_auto_coil = "Auto Dream Coil",
		pkp_auto_coil_tip = "Automatically Blink + Dream Coil when enough enemy heroes group together. Also chains Phase Shift -> Wind Waker / Eul when Scepter Coil Bridge is enabled.",
		pkp_auto_coil_min = "Min Enemies for Auto Coil",
		pkp_auto_coil_hp = "Don't Auto Coil if HP <",
		pkp_auto_coil_blink = "Use Blink for Auto Coil",
		pkp_gear_coil_blink = "Auto Coil Blink Settings",
		pkp_auto_coil_rift = "Follow Up With Waning Rift",
		pkp_auto_coil_block = "Block Manual Orders Briefly",
		pkp_auto_coil_block_tip = "Briefly block accidental move clicks during Auto Coil initiation.",
		pkp_auto_coil_need_escape = "Require Escape Ready Before Blink",
		pkp_auto_coil_need_escape_tip = "Block Auto Coil Blink if both Illusory Orb and Phase Shift are on cooldown.",
		pkp_auto_coil_safe_blink = "Safe Outer-Edge Blink Landing",
		pkp_auto_coil_safe_blink_tip = "Blink to the safest outer edge within Dream Coil cast range (avoiding towers, AoE hazards, and enemy clusters) instead of center.",
		pkp_auto_coil_safe_rift = "Safe Back-Hop Waning Rift",
		pkp_auto_coil_safe_rift_tip = "After Auto Coil, clip enemies with the outer edge of Waning Rift and hop outward instead of jumping into the center.",
		pkp_auto_coil_auto_escape = "Auto Escape After Auto Coil",
		pkp_auto_coil_auto_escape_tip = "If enemies threaten nearby after Auto Coil (with or without Scepter), run Escape Orb -> Phase Shift -> Safe Jaunt (or Wind Waker / Eul).",

		pkp_auto_dodge = "Auto Phase Shift Dodger",
		pkp_auto_dodge_tip = "Automatically dodge incoming spells, skillshots, and lethal attacks with Phase Shift.",
		pkp_dodge_spells = "Dodge Targeted Spell Projectiles",
		pkp_dodge_linear = "Dodge Linear Skillshots",
		pkp_dodge_sidestep = "Prefer Sidestep (Powershot / Daggers / Skillshots)",
		pkp_dodge_sidestep_tip = "Sidestep linear skillshots (Powershot, Impalement Arts, Arrow, Hook, etc.) laterally when there is enough time instead of wasting Phase Shift; keeps Phase Shift as last-second fallback.",
		pkp_dodge_turn_wheel = "Turn Away From Wheel of Wonder",
		pkp_dodge_turn_wheel_tip = "Automatically turn Puck away from Ringmaster's Wheel of Wonder center so it never mesmerizes or pulls you in.",
		pkp_dodge_anim = "Dodge Dangerous Instant AoE Casts",
		pkp_dodge_anim_tip = "Phase Shift when nearby enemies begin RP, Ravage, Axe Call, Chronosphere, Hoof Stomp, etc.",
		pkp_dodge_lethal = "Dodge Lethal Attacks",
		pkp_dodge_lethal_tip = "Always Phase Shift attacks that would kill Puck.",
		pkp_dodge_puckish = "Puckish Auto-Attack Farming",
		pkp_dodge_puckish_tip = "Outside combo/escape, tap Phase Shift on enemy hero/tower attacks when HP/MP is low for Puckish heal.",
		pkp_dodge_puckish_hp = "Puckish HP/MP Threshold",
		pkp_dodge_lead_ms = "Dodge Lead Time",
		pkp_dodge_lead_ms_tip = "Milliseconds before projectile impact to cast Phase Shift.",
		pkp_dodge_quick_release = "Quick-Release After Dodge",
		pkp_dodge_quick_release_tip = "Exit Phase Shift shortly after the dodged projectile passes if safe.",
		pkp_dodge_use_eul = "Backup Dodge With Eul / Wind Waker",
		pkp_dodge_use_eul_tip = "Self-cast Eul or Wind Waker to dodge dangerous spells when Phase Shift is on cooldown or silenced.",

		pkp_auto_interrupt = "Auto Interrupt TP / Channels",
		pkp_auto_interrupt_tip = "Interrupt enemy teleports and dangerous channeling spells.",
		pkp_interrupt_tp = "Interrupt Teleport Scrolls",
		pkp_interrupt_channels = "Interrupt Channeling Spells",
		pkp_interrupt_tools = "Interrupt Abilities / Items",
		pkp_auto_rift_storm = "Auto Waning Rift vs Storm Ball Lightning",
		pkp_auto_rift_storm_tip = "Automatically silence Storm Spirit with Waning Rift the instant his Ball Lightning cast/arrival ends within range so he cannot keep zipping or cast spells.",
		pkp_auto_ks = "Auto Killsteal",
		pkp_auto_ks_tip = "Finish low-HP enemy heroes with exact post-resistance & barrier damage calculation.",
		pkp_ks_tools = "Killsteal Abilities / Items",

		pkp_orb_max_range = "Clamp Manual Blink to Max Range",
		pkp_orb_max_range_tip = "Prevents Blink Dagger 4/5 overshoot penalty on manual casts (clamps to exact max range + cast range bonus).",
		pkp_orb_auto_jaunt_expire = "Auto-Jaunt Before Escape Orb Expires",
		pkp_orb_auto_jaunt_expire_tip = "Automatically casts Ethereal Jaunt right before an escape/combo Orb disappears.",
		pkp_orb_auto_jaunt_manual = "Auto-Jaunt Manual Q Orbs Before Expiry",
		pkp_orb_auto_jaunt_manual_tip = "Also auto-jaunt right before manually cast Q Orbs expire (when flying away from enemies).",
		pkp_orb_auto_jaunt_low = "Panic Auto-Jaunt on Low HP",
		pkp_orb_auto_jaunt_low_tip = "Automatically Jaunt to any flying Orb if HP drops low while in danger and Orb is in a safer spot.",
		pkp_orb_panic_hp = "Panic Jaunt HP%",

		-- Panel & Visuals
		pkp_inv_item_badges = "HUD Inventory Item Toggle (On/Off)",
		pkp_inv_item_badges_tip = "Click On/Off directly on inventory item slots to enable/disable in combo.",
		pkp_inv_hotkey_toggle = "Quick Alt + Click Anywhere on Slot",
		pkp_inv_hotkey_toggle_tip = "Allow Alt+LMB anywhere on an inventory slot to toggle combo usage.",
		pkp_inv_ctrl_toggle = "Misclick Guard (Require Ctrl + Click)",
		pkp_inv_ctrl_toggle_tip = "Prevents accidental toggling when dragging items between inventory slots. Hold Ctrl and click an item to toggle it.",

		pkp_vis_enable = "Enable World Visuals",
		pkp_vis_enable_tip = "Master switch for all Puck world visuals (Best Coil, Orb Tracker, Phase Helper, Tether Radius).",
		pkp_vis_coil_best = "Draw Best Dream Coil Spot",
		pkp_vis_coil_best_tip = "Draws optimal multi-hero Dream Coil zone using the Min Enemies value from Auto Usage -> Auto Dream Coil.",
		pkp_vis_coil_color = "Coil Indicator Color",
		pkp_vis_orb = "Draw Live Illusory Orb Tracker",
		pkp_vis_orb_tip = "Shows Orb trajectory, endpoint marker, live radius, and Jaunt timer.",
		pkp_vis_phase = "Phase Shift Facing & Blink Helper",
		pkp_vis_phase_tip = "Shows 0-turn instant Blink arrow, progress ring, and Blink cooldown timer while phased.",
		pkp_vis_tether = "Draw Dream Coil Break Radius (600)",
		pkp_vis_tether_tip = "Draws the true 600-unit Dream Coil break zone and tension lines to coiled enemies.",
		pkp_vis_killable = "Killable Indicator (Magic Burst)",
		pkp_vis_killable_tip = "Shows a compact KILLABLE badge above enemies when your ready magic burst can finish them.",
		pkp_vis_blink_cd = "Blink Damage Cooldown Timer",
		pkp_vis_blink_cd_tip = "Displays a compact 3-second countdown below Puck when Blink Dagger is on damage cooldown.",
		pkp_hud_killable = "KILLABLE",
		pkp_auto_coil_break = "Force Dream Coil Break (Force / Pike / Harpoon)",
		pkp_auto_coil_break_tip = "Automatically uses Force Staff, Hurricane Pike, Psychic Headband, or Harpoon to push/pull coiled enemies past the 600u break radius.",
		pkp_wave_clear_key = "Safe Split-Push / Wave Clear",
		pkp_wave_clear_key_tip = "Hold to clear a creep wave safely: Illusory Orb toward safety -> Waning Rift -> Phase Shift (if enemies near) -> Ethereal Jaunt out.",
		pkp_bind_wave_clear = "Puck Pro: Safe Wave Clear",
		pkp_eul_anti_setup = "Anti-Setup Eul Guard",
		pkp_eul_anti_setup_tip = "Avoid self-casting stationary Eul's Scepter when nearby enemies have ready setup stuns (Chrono, Call, RP, Burrowstrike, Aether Remnant, Scepter Resonant Pulse, Hex, etc.); prefers Blink/Jaunt or Wind Waker.",
		pkp_auto_wand_faerie = "Auto Magic Wand / Faerie Fire",
		pkp_auto_wand_faerie_tip = "Automatically pops Magic Stick, Magic Wand, Holy Locket, or Faerie Fire on low HP or before lethal damage when Phase Shift is unavailable.",
		pkp_wand_hp_pct = "Wand / Faerie HP%",

		-- Additional Settings
		pkp_target_style = "Target Lock Style",
		pkp_target_style_tip = "Locked keeps your first target while holding Combo; Closest to Cursor switches freely.",
		pkp_target_locked = "Locked",
		pkp_target_free = "Closest to Cursor",
		pkp_target_radius = "Search Radius",
		pkp_target_radius_tip = "Maximum cursor search distance for picking a combo target.",
		pkp_target_indicator = "Show Target Ring",
		pkp_gear_target_ind = "Target Ring Settings",
		pkp_target_ind_size = "Ring Size",
		pkp_target_ind_alpha = "Opacity",
		pkp_target_ind_color = "Ring Color",
		pkp_target_tracer = "Target Tracer",
		pkp_target_tracer_tip = "Subtle translucent line from Puck to the locked combo target in fights.",
		pkp_target_works_on = "Works On",
		pkp_target_works_on_tip = "Additional unit types eligible as combo targets.",
		pkp_target_unsafe = "Unsafe Target Select",
		pkp_target_unsafe_tip = "Prefer closest enemy to hero even outside cursor lock.",

		pkp_hitrun = "Hit and Run",
		pkp_hitrun_tip = "Cancel backswing and step between attacks in combo.",
		pkp_attack_in_combo = "Attack in Combo",
		pkp_attack_in_combo_tip = "Automatically weave right-click attacks onto the combo target.",
		pkp_move_style = "Combo Movement",
		pkp_move_style_tip = "Choose how Puck moves while holding Combo.",
		pkp_move_enemy = "To Enemy",
		pkp_move_cursor = "To Cursor",
		pkp_move_none = "Stay Still",
		pkp_no_target_mode = "If No Target",
		pkp_no_target_mode_tip = "Behavior while holding Combo when no valid target is found.",
		pkp_no_target_move = "Move to Cursor",
		pkp_no_target_idle = "Stay Still",
		pkp_keep_distance = "Keep Distance %",
		pkp_keep_distance_tip = "Preferred attack-range percentage to maintain during Hit and Run.",
		pkp_kiting = "Kiting (Hit & Step Away)",
		pkp_kiting_tip = "After every attack, immediately step away from the enemy on attack cooldown, then attack again (independent of Keep Distance %).",

		pkp_unit_control = "Units in Combo",
		pkp_unit_control_tip = "Command illusions (Manta / Illusion Rune / Prism) and summons (Book of the Dead) during combo.",
		pkp_unit_types = "Controlled Unit Types",
		pkp_unit_attack = "Attack Combo Target",

		-- Visuals & Badge Strings
		pkp_hud_blink_ready = "BLINK READY",
		pkp_hud_orb_tag = "ORB",
		pkp_hud_escape_orb = "SAFE ORB",
		pkp_hud_coil_ready = "READY",
		pkp_hud_coil_blink = "BLINK",
		pkp_hud_fj_tp = "FOUNTAIN TP",
		pkp_hud_fj_refill = "REFILL -> JAUNT",
		pkp_badge_on = "On",
		pkp_badge_off = "Off",
	},
	ru = {
		-- Groups
		pkp_group_combo = "Комбо",
		pkp_group_items = "Предметы и приоритет",
		pkp_group_escape = "Эскейп и мобильность",
		pkp_group_coil = "Авто Dream Coil",
		pkp_group_dodge = "Авто Phase Shift (Доджер)",
		pkp_group_interrupt = "Авто-сбив и Киллстил",
		pkp_group_orb = "Помощник Орбы и Блинка",
		pkp_group_visuals = "Визуалы в мире",
		pkp_group_target = "Выбор цели",
		pkp_group_hitrun = "Хит-энд-ран",
		pkp_group_units = "Контроль юнитов",
		pkp_group_hud_ind = "Индикаторы предметов",
		pkp_group_update = "Автообновление",

		-- Auto Update
		pkp_upd_mode = "Режим",
		pkp_upd_mode_tip = "Спрашивать: показывает компактную карточку с изменениями и выбором. Авто: ставит сам в главном меню. Выкл: только вручную.",
		pkp_upd_m_ask = "Спрашивать",
		pkp_upd_m_auto = "Авто",
		pkp_upd_m_off = "Выкл",
		pkp_upd_status_lbl = "v3.7.9",
		pkp_upd_check = "Проверить / Обновить",
		pkp_upd_check_tip = "Проверить новую версию на GitHub и открыть карточку обновления.",
		pkp_upd_changelog = "Что нового",
		pkp_upd_changelog_tip = "Открыть краткий список изменений текущей или новой версии.",
		pkp_upd_reload = "Перезагрузить скрипты",
		pkp_upd_reload_tip = "Сразу перезагрузить скрипты Umbrella для применения обновления.",
		pkp_upd_st_idle = "%s (последняя)",
		pkp_upd_st_checking = "%s (проверка...)",
		pkp_upd_st_downloading = "Скачивание %s...",
		pkp_upd_st_avail = "Доступна %s",
		pkp_upd_st_ready = "Готова %s (релоад)",
		pkp_upd_st_err = "%s (нет ответа)",
		pkp_upd_st_nowrite = "%s (ошибка записи)",
		pkp_upd_st_off = "%s (авто выкл)",
		pkp_upd_st_dup = "%s (дубликаты: %d)",
		pkp_upd_card_title = "Puck Pro",
		pkp_upd_card_sub_avail = "Доступно обновление",
		pkp_upd_card_sub_done = "Установлено",
		pkp_upd_card_sub_cur = "Что нового",
		pkp_upd_card_dl = "Скачиваем обновление...",
		pkp_upd_card_ready = "Обновление готово. Перезагрузите скрипты.",
		pkp_upd_card_fallback = "Улучшения стабильности и мелкие исправления.",
		pkp_upd_btn_update = "Обновить",
		pkp_upd_btn_later = "Позже",
		pkp_upd_btn_skip = "Пропустить",
		pkp_upd_btn_reload = "Перезагрузить",
		pkp_upd_btn_ok = "Понятно",
		pkp_upd_toast_ready = "[Puck Pro] Обновлён до %s! Перезагрузка...",
		pkp_upd_toast_avail = "[Puck Pro] Доступна новая версия %s",
		pkp_upd_toast_latest = "[Puck Pro] У вас уже последняя версия (%s)",
		pkp_upd_toast_dedup = "[Puck Pro] Удалены дубликаты скрипта (%d шт.), оставлен puck_pro.lua.",
		pkp_upd_toast_dedup_lock = "[Puck Pro] Найдены дубликаты скрипта (%d шт.) в папке scripts/, не удалось удалить автоматически. Удалите лишние puck_pro*.lua вручную.",

		-- Main / Combo
		pkp_enable = "Включить",
		pkp_enable_tip = "Главный переключатель скрипта Puck Pro.",
		pkp_gear_core = "Тайминги и безопасность",
		pkp_debug = "Отладочный лог",
		pkp_debug_tip = "Писать трассировку комбо, предметов, доджа и эскейпа в debug.log.",
		pkp_manual_pause = "Пауза после ручного каста",
		pkp_manual_pause_tip = "Приостанавливает пассивные авто-функции после вашего ручного каста.",
		pkp_shield_smart = "Умная проверка Lotus / BKB / щитов",
		pkp_shield_smart_tip = "Не тратить таргетные предметы в активный Lotus Orb, Mirror Shield, Counterspell и BKB.",
		pkp_umbrella_synergy = "Синхронизация с Humanizer",
		pkp_umbrella_synergy_tip = "Контроль очереди Humanizer для мгновенного комбо без спама.",
		pkp_keep_phase = "Защищать активный Phase Shift",
		pkp_keep_phase_tip = "Не сбивать активный Phase Shift пассивными действиями (в комбо и эскейпе выход работает корректно).",

		pkp_combo_key = "Клавиша комбо",
		pkp_combo_key_tip = "Удерживайте для мгновенной инициации и прокаста в цель.",
		pkp_bind_combo = "Puck Pro: Комбо",

		pkp_coil_key = "Прокаст через Dream Coil",
		pkp_coil_key_tip = "Удерживайте: Blink + лучший Dream Coil + Waning Rift, после чего автоматически продолжается единый про-прокаст.",
		pkp_bind_coil = "Puck Pro: Прокаст через Dream Coil",
		pkp_poke_key = "Харасс без ульта (Poke Combo)",
		pkp_poke_key_tip = "Poke Combo в полном и наглом варианте! Пак выкидывал ВООБЩЕ ВСЕ включённые атакующие скиллы и предметы (включая Ethereal Blade и активные атакующие нейтралки), КРОМЕ Dream Coil (ульта), Refresher Orb и ченнелинг-предметов вроде Meteor Hammer / Starforge",
		pkp_bind_poke = "Puck Pro: Харасс без ульта",
		pkp_coil_cursor_lock = "Coil по цели под курсором",
		pkp_coil_cursor_lock_tip = "При удержании клавиши Прокаста через Dream Coil ульта гарантированно цепляет врага ближе к вашему курсору (со смещением на соседних врагов рядом с ним), вместо того чтобы улетать в другую группу героев.",
		pkp_builtin_warn = "ВЫКЛЮЧИ ОСНОВНОЙ СКРИПТ!",
		pkp_builtin_warn_sub = "Отключите стандартный Puck: Heroes -> Hero List -> Puck -> Main Settings -> Enable",
		pkp_pos_threat_blink = "Умная точка приземления Blink",
		pkp_pos_threat_blink_tip = "Перебирает 12 точек вокруг цели и обходит скопления врагов, мили-дизейблеров, вражеские вышки и опасные AoE на земле (Macropyre, Acid Spray, Static Storm, Arena).",
		pkp_pos_hg_fog = "Абуз хайграунда и тумана / деревьев",
		pkp_pos_hg_fog_tip = "Даёт приоритет возвышенностям (HG) и карманам у деревьев/в тумане при выборе точек для Blink, Back-Hop Waning Rift и полёта Wind Waker.",
		pkp_pos_anti_cluster_rift = "Анти-кластер для Back-Hop Rift и фланга",
		pkp_pos_anti_cluster_rift_tip = "Учитывает всех врагов в радиусе 1000u, чтобы отскок Waning Rift и фланги уводили в реально пустой сектор, а не в лицо второму врагу.",
		pkp_pos_threat_spacing = "Адаптивная дистанция под врагов",
		pkp_pos_threat_spacing_tip = "Держит дистанцию >=460u от готовых мили-дизейблеров (Axe, Magnus, Slardar, Centaur, LC и др.), но прижимается к Drow Ranger (<330u) и Sniper.",
		pkp_pre_phase_facing = "Разворот перед Phase Shift",
		pkp_pre_phase_facing_tip = "Заранее доворачивает Пака к безопасному флангу перед уходом в Phase Shift, чтобы Zero-Turn Blink выходил ровно в нужную сторону за 0.00с.",
		pkp_triangle_kite = "Треугольный кайт (смена оси)",
		pkp_triangle_kite_tip = "Меняет угол фланга на ~120° при каждом репозишне (Blink / закрученная Орба / Wind Waker), не давая врагам зажать Пака в угол.",
		pkp_off_target_control = "Сплит-контроль по второй цели",
		pkp_off_target_control_tip = "Автоматически даёт Hex / Orchid / Bloodthorn во вражеского сейвера (Dazzle, Oracle, Shadow Demon, Abaddon) или контр-инициатора рядом, не прерывая бурст в основную цель.",
		pkp_flank_refresher = "Сейф-рефреш с фланга",
		pkp_flank_refresher_tip = "Сначала выпрыгивает на безопасный фланг (Jaunt / Blink), затем жмёт Refresher Orb и заходит на 2-й круг с нового угла (при 2+ врагах в Coil рефрешит сразу на месте).",
		pkp_reengage_timer = "Окно под BKB / Aegis / Reincarnation",
		pkp_reengage_timer_tip = "Кайтит и держит позицию на границе радиуса во время вражеского BKB, Aegis или ульта Wraith King, выдавая Dream Coil + Waning Rift в 0-й тик окончания.",

		pkp_gear_elusive = "Настройки про-комбо (Урон + Сейф)",
		pkp_elusive_phase_stall = "Аганим Coil: Phase Shift перед Ветрами",
		pkp_elusive_phase_stall_tip = "В Автоиспользовании прожимать Phase Shift перед Wind Waker / Eul на себя во время активного Аганим Dream Coil.",
		pkp_elusive_auto_exit = "Авто-уход (Jaunt / Blink)",
		pkp_elusive_auto_exit_tip = "Автоматически делать Ethereal Jaunt на закрученную орбу или репозишн-Blink на безопасную боевую дистанцию.",
		pkp_elusive_exit_hp = "Экстренный уход при HP% (0% = Выкл)",
		pkp_elusive_exit_hp_tip = "Немедленно запускать экстренный сейв (Орба / Jaunt / Blink / Fallen Sky / Wind Waker), если HP Puck опустилось ниже порога. Поставьте 0%, чтобы отключить авто-побег в комбо.",
		pkp_elusive_use_windwaker = "Ветра после Ethereal Jaunt (Wind Waker / Eul)",
		pkp_elusive_use_windwaker_tip = "В основном комбо автоматически поднимать себя в Wind Waker (с отлётом на фланг) или Eul сразу после Ethereal Jaunt (а также под Аганим Coil, если орба не летит).",
		pkp_full_dmg_eblade_first = "Ethereal перед скиллами",
		pkp_full_dmg_eblade_first_tip = "Давать Ethereal Blade сразу после Hex/Silence, чтобы Dream Coil, Waning Rift, закрученная Орба и Dagon нанесли максимум урона.",
		pkp_scepter_coil_first = "Приоритет Dream Coil с Аганимом",
		pkp_scepter_coil_first_tip = "С Аганимом давать Dream Coil до Waning Rift, чтобы ульта сразу начала стрелять.",
		pkp_scepter_block_eblade = "Придерживать Ethereal под Аганим Coil",
		pkp_scepter_block_eblade_tip = "Не вешать Ethereal Blade во время стрельбы Аганим Coil (если маг-прокаст не добивает), чтобы не блокировать физ-тычки Coil.",
		pkp_safe_rift_hop = "Отскок Waning Rift назад",
		pkp_safe_rift_hop_tip = "Смещать прыжок Waning Rift назад/вбок от цели, сохраняя попадание по врагу краем AoE.",

		pkp_combo_abilities = "Способности в комбо",
		pkp_combo_abilities_tip = "Выберите, какие скиллы Puck использовать в комбо.",

		pkp_coil_min_combo = "Мин. врагов для Coil в комбо",
		pkp_coil_min_combo_tip = "Минимальное число врагов для применения Dream Coil в комбо.",
		pkp_aoe_cluster = "Мульти-цель AoE",
		pkp_aoe_cluster_tip = "Слегка смещать Dream Coil и Waning Rift к соседним врагам, не теряя основную цель.",
		pkp_jaunt_chase = "Авто-Jaunt для догона",
		pkp_jaunt_chase_tip = "Автоматически прыгать на атакующую орбу, когда она долетает до цели.",
		pkp_fog_combo_time = "Продолжать AoE в туман войны",
		pkp_fog_combo_time_tip = "Сколько секунд продолжать кастовать AoE-скиллы в последнюю видимую позицию цели.",

		-- Items (invoker_pro.lua parity)
		pkp_items_enable = "Использование предметов и условия",
		pkp_items_enable_tip = "Полная система предметов, приоритетов и условий как в Invoker Pro.",
		pkp_gear_items = "Условия предметов",
		pkp_bkb_enemies = "BKB: мин. врагов рядом",
		pkp_bkb_enemies_tip = "Минимум врагов поблизости для автоматического BKB в комбо.",
		pkp_bkb_hp = "Порог HP для BKB / сейвов",
		pkp_bkb_hp_tip = "Порог HP% для BKB, Glimmer, Ghost, Bloodstone, Blade Mail, Pipe, Crimson, Manta.",
		pkp_self_items_outside = "Авто-защитные предметы вне комбо",
		pkp_self_items_outside_tip = "Прожимать включённые защитные предметы при низком HP, сайленсе или руте даже без удержания комбо.",
		pkp_hex_no_overlap = "Не накладывать Hex поверх стана",
		pkp_hex_no_overlap_tip = "Не тратить Hex/Abyssal, если цель уже в стане/хексе дольше 0.35с.",
		pkp_root_in_hex = "Разрешить рут поверх Hex",
		pkp_root_in_hex_tip = "Разрешить Atos / Gleipnir, пока цель находится в Hex.",
		pkp_mhammer_ctrl = "Meteor Hammer только в контроль",
		pkp_mhammer_ctrl_tip = "Кастовать Meteor Hammer / Starforge только по цели в стане, хексе, руте или циклоне.",
		pkp_refresher_min_cd = "Refresher: мин. скиллов на КД",
		pkp_refresher_min_cd_tip = "Сколько ключевых скиллов (Coil, Rift, Hex, Orb) должны быть на КД для Refresher.",
		pkp_blink_mode = "Режим Блинка",
		pkp_blink_mode_tip = "Выкл = вручную; Инициация = всегда врыв; Умный = когда цель вне радиуса скиллов/предметов.",
		pkp_blink_off = "Выкл",
		pkp_blink_init = "Инициация",
		pkp_blink_smart = "Умный",
		pkp_blink_safe_dist = "Отступ Блинка от цели",
		pkp_blink_safe_dist_tip = "Держать эту дистанцию от цели при прыжке (0 = прямо в цель).",

		pkp_off_items = "Атакующие предметы",
		pkp_off_items_tip = "Перетаскивайте иконки для приоритета (синхронизировано с кнопками Вкл/Выкл в инвентаре).",
		pkp_self_items = "Защитные предметы",
		pkp_self_items_tip = "Предметы выживания и баффы на себя (синхронизировано с кнопками в инвентаре).",
		pkp_linkens = "Сбив Linken's Sphere",
		pkp_linkens_tip = "Приоритет сбивания Линки перед Hex / Orchid / Bloodthorn / Dagon / Ethereal.",
		pkp_neutrals_enable = "Нейтральные предметы",
		pkp_neutrals_enable_tip = "Автоматические атакующие и защитные нейтралки (включая сейвы вне комбо).",
		pkp_gear_neutrals = "Условия нейтралок",
		pkp_neutral_save_hp = "Защитная нейтралка при HP%",
		pkp_fallen_sky_ctrl = "Fallen Sky только в контроль",
		pkp_fallen_sky_ctrl_tip = "Использовать Fallen Sky только по цели в контроле или на приземление из циклона.",
		pkp_neutral_off = "Атакующие нейтралки",
		pkp_neutral_def = "Защитные нейтралки",

		-- Escape & Mobility
		pkp_escape_key = "Клавиша эскейпа",
		pkp_escape_key_tip = "Удерживайте для умного планировщика побега: в 0-й тик подбирает лучшую связку скиллов и предметов (Blink с обходом угроз и прыжком через клифы, Сфера -> Phase Shift -> безопасный Jaunt, пережидает КД Блинка в фазе/Wind Waker, сайленс-прыжок Waning Rift, диспел и инвиз).",
		pkp_bind_escape = "Puck Pro: Эскейп",
		pkp_fountain_jaunt_key = "Фонтан-Jaunt (TP + Рефилл Орбой)",
		pkp_fountain_jaunt_key_tip = "Нажмите один раз: кидает Illusory Orb в сторону фонтана (широкая дуга Curveball на макс. время), делает TP на фонтан, пьёт Bottle и сам прожимает Ethereal Jaunt обратно с полным HP/MP и Bottle!",
		pkp_bind_fountain_jaunt = "Puck Pro: Фонтан-Jaunt",
		pkp_escape_dir = "Направление эскейпа",
		pkp_escape_dir_tip = "Куда направлять Illusory Orb, Blink, Fallen Sky и Force Staff при эскейпе.",
		pkp_dir_fountain = "К фонтану",
		pkp_dir_cursor = "К курсору",
		pkp_dir_away = "От врагов",
		pkp_escape_items = "Предметы для эскейпа",
		pkp_escape_items_tip = "Актуальные предметы эскейпа для Puck (Fallen Sky, Wind Waker, Eul, Caduceus, Force Staff, Hurricane Pike, Manta, Disperser, Lotus, Glimmer, Silver Edge, Shadow Blade, Crella's Crozier, Ghost, Ethereal Blade, BKB, Minotaur Horn). Перетаскивайте для приоритета.",
		pkp_escape_phase_blink = "Мгновенный Blink из Phase Shift",
		pkp_escape_phase_blink_tip = "Мгновенно блинкаться из Phase Shift сразу при готовности Blink Dagger.",
		pkp_escape_facing_blink = "Blink по взгляду (без поворота)",
		pkp_escape_facing_blink_tip = "При врагах рядом блинкаться строго по взгляду Puck из Phase Shift (0.00с поворота).",
		pkp_escape_auto_jaunt = "Авто-Jaunt перед концом орбы",
		pkp_escape_auto_jaunt_tip = "Автоматически прожимать Ethereal Jaunt перед исчезновением орбы эскейпа.",

		-- Auto Usage
		pkp_auto_coil = "Авто Dream Coil",
		pkp_auto_coil_tip = "Автоматически давать Blink + Dream Coil при скоплении врагов. При включённой «Аганим Coil: связка Wind Waker / Eul» автоматически продлевает Аганим-ульту через Phase Shift -> Wind Waker / Eul.",
		pkp_auto_coil_min = "Мин. врагов для авто-Coil",
		pkp_auto_coil_hp = "Не давать авто-Coil при HP <",
		pkp_auto_coil_blink = "Использовать Blink для авто-Coil",
		pkp_gear_coil_blink = "Настройки Blink для авто-Coil",
		pkp_auto_coil_rift = "Добивать Waning Rift после Coil",
		pkp_auto_coil_block = "Кратко блокировать ручные клики",
		pkp_auto_coil_block_tip = "Защита от случайной отмены каста при срабатывании авто-Coil.",
		pkp_auto_coil_need_escape = "Проверка наличия отхода перед Blink",
		pkp_auto_coil_need_escape_tip = "Запрещает авто-блинк в точку Coil, если и Illusory Orb, и Phase Shift одновременно на КД.",
		pkp_auto_coil_safe_blink = "Безопасная точка для Blink",
		pkp_auto_coil_safe_blink_tip = "Вместо центра Coil прыгает на самый безопасный внешний край в радиусе каста Dream Coil (в обход вышек, AoE и скопления врагов).",
		pkp_auto_coil_safe_rift = "Безопасный отскок Waning Rift",
		pkp_auto_coil_safe_rift_tip = "После авто-Coil задевает врагов краем AoE и отпрыгивает в безопасную сторону (Back-Hop) вместо прыжка внутрь.",
		pkp_auto_coil_auto_escape = "Авто-уход после авто-Coil",
		pkp_auto_coil_auto_escape_tip = "При угрозе рядом после авто-Coil (в т.ч. без Аганима) запускает отход: сейв-Orb -> Phase Shift -> безопасный Jaunt (либо Wind Waker / Eul).",

		pkp_auto_dodge = "Авто Phase Shift (Доджер)",
		pkp_auto_dodge_tip = "Автоматически уклоняться от скиллов, скиллшотов и смертельных атак через Phase Shift.",
		pkp_dodge_spells = "Доджить направленные снаряды скиллов",
		pkp_dodge_linear = "Доджить линейные скиллшоты",
		pkp_dodge_sidestep = "Отходить в сторону от скиллшотов (Powershot / Кинжалы)",
		pkp_dodge_sidestep_tip = "Сдвигаться в сторону от линейных скиллшотов (Powershot, Impalement Arts, Arrow, Hook и др.), если хватает времени выйти пешком, не тратя зря Phase Shift (оставляет фазу на крайний случай).",
		pkp_dodge_turn_wheel = "Отворачиваться от Wheel of Wonder",
		pkp_dodge_turn_wheel_tip = "Автоматически отворачивает Пака от ульты Ringmaster (Wheel of Wonder), чтобы не тянуло в центр и не вешало оцепенение.",
		pkp_dodge_anim = "Доджить опасные AoE-касты (RP/Ravage/Call)",
		pkp_dodge_anim_tip = "Уходить в Phase Shift при замахе врага на RP, Ravage, Call, Chronosphere, Hoof Stomp и т.п.",
		pkp_dodge_lethal = "Доджить смертельные тычки",
		pkp_dodge_lethal_tip = "Всегда уклоняться от атак, которые убьют Puck.",
		pkp_dodge_puckish = "Фарм хила Puckish (додж тычек)",
		pkp_dodge_puckish_tip = "Вне комбо/эскейпа доджить тычки героев/вышек при низком HP/MP ради пассивки Puckish.",
		pkp_dodge_puckish_hp = "Порог HP/MP для Puckish",
		pkp_dodge_lead_ms = "Запас тайминга доджа",
		pkp_dodge_lead_ms_tip = "За сколько миллисекунд до попадания прожимать Phase Shift.",
		pkp_dodge_quick_release = "Быстрый выход после доджа",
		pkp_dodge_quick_release_tip = "Выходить из Phase Shift сразу после пролёта снаряда, если угроз больше нет.",
		pkp_dodge_use_eul = "Додж через Eul / Wind Waker при КД фазы",
		pkp_dodge_use_eul_tip = "Поднимать себя в ветра от опасных скиллов и смертельных тычек, когда Phase Shift на КД или в сайленсе.",

		pkp_auto_interrupt = "Авто-сбив TP и ченнелингов",
		pkp_auto_interrupt_tip = "Автоматически сбивать телепорты и прерываемые ультимейты врагов.",
		pkp_interrupt_tp = "Сбивать телепорты (TP)",
		pkp_interrupt_channels = "Сбивать ченнелинг-скиллы",
		pkp_interrupt_tools = "Чем сбивать",
		pkp_auto_rift_storm = "Авто Waning Rift по прилёту Storm (Ball Lightning)",
		pkp_auto_rift_storm_tip = "Мгновенно даёт сайленс Waning Rift в Storm Spirit на выходе/замахе Ball Lightning рядом с Паком, не давая ему продолжать лететь и жать кнопки.",
		pkp_auto_ks = "Авто-киллстил",
		pkp_auto_ks_tip = "Добивать врагов с точным расчётом маг. резиста, спелл-ампа и барьеров.",
		pkp_ks_tools = "Чем добивать",

		pkp_orb_max_range = "Фикс максимальной дальности Blink",
		pkp_orb_max_range_tip = "Убирает штраф 4/5 дальности при ручном касте Blink Dagger (прыжок ровно на макс. дальность + бонус).",
		pkp_orb_auto_jaunt_expire = "Авто-Jaunt перед концом сейв-орбы",
		pkp_orb_auto_jaunt_expire_tip = "Автоматически прожимает Ethereal Jaunt перед исчезновением сейв-/эскейп-орбы.",
		pkp_orb_auto_jaunt_manual = "Авто-Jaunt и на ручную Q-орбу в конце",
		pkp_orb_auto_jaunt_manual_tip = "Также прыгать на вручную брошенную Q-орбу перед её исчезновением (если она летит от врагов).",
		pkp_orb_auto_jaunt_low = "Паник-Jaunt при низком HP",
		pkp_orb_auto_jaunt_low_tip = "Автоматически прыгать на любую летящую орбу при низком HP и угрозе, если орба в более безопасной точке.",
		pkp_orb_panic_hp = "Порог HP% для паник-Jaunt",

		-- Panel & Visuals
		pkp_inv_item_badges = "Индикатор предметов (Вкл/Выкл в инвентаре)",
		pkp_inv_item_badges_tip = "Кликабельные кнопки Вкл/Выкл прямо на слотах предметов справа снизу.",
		pkp_inv_hotkey_toggle = "Быстрый Alt + ЛКМ по всему слоту",
		pkp_inv_hotkey_toggle_tip = "Разрешить переключать Вкл/Выкл по Alt+ЛКМ на любом месте слота.",
		pkp_inv_ctrl_toggle = "Защита от мисклика (Ctrl + ЛКМ)",
		pkp_inv_ctrl_toggle_tip = "Предотвращает случайное переключение при перетаскивании предметов. Удерживайте Ctrl и кликните по слоту.",

		pkp_vis_enable = "Включить визуалы в мире",
		pkp_vis_enable_tip = "Общий переключатель всех визуалов Puck в мире (точка Coil, трекер Orb, Phase Shift, радиус разрыва Coil).",
		pkp_vis_coil_best = "Показывать лучшую точку Dream Coil",
		pkp_vis_coil_best_tip = "Рисует зону лучшего мульти-Coil, берёт мин. врагов напрямую из Авто-использования (Мин. врагов для авто-Coil).",
		pkp_vis_coil_color = "Цвет индикатора Coil",
		pkp_vis_orb = "Трекер летящей Illusory Orb",
		pkp_vis_orb_tip = "Рисует траекторию орбы, конечную точку, кольцо и таймер Jaunt.",
		pkp_vis_phase = "Помощник Phase Shift (взгляд и Blink)",
		pkp_vis_phase_tip = "Показывает стрелку 0-turn Blink, кольцо длительности и КД Блинка в фазе.",
		pkp_vis_tether = "Радиус разрыва Dream Coil (600)",
		pkp_vis_tether_tip = "Рисует реальную зону разрыва 600 ед. вокруг центра Dream Coil и линии натяжения к врагам.",
		pkp_vis_killable = "Индикатор «Убиваю с прокаста»",
		pkp_vis_killable_tip = "Показывает компактную метку на врагах, которых хватает убить текущим маг-прокастом.",
		pkp_vis_blink_cd = "Таймер КД Blink от урона (3с)",
		pkp_vis_blink_cd_tip = "Показывает отсчёт 3-секундного КД сбитого Blink Dagger прямо под Паком.",
		pkp_hud_killable = "УБИВАЮ",
		pkp_auto_coil_break = "Авто-разрыв Dream Coil (Force / Pike / Harpoon)",
		pkp_auto_coil_break_tip = "Автоматически выталкивает/притягивает врага под Dream Coil за радиус 600 с помощью Force Staff, Hurricane Pike, Psychic Headband или Harpoon.",
		pkp_wave_clear_key = "Безопасный сплит-пуш (Wave Clear)",
		pkp_wave_clear_key_tip = "Удерживайте для безопасного отпуша пачки: Illusory Orb в сторону базы/леса -> Waning Rift -> Phase Shift (если враги рядом) -> Ethereal Jaunt.",
		pkp_bind_wave_clear = "Puck Pro: Сплит-пуш",
		pkp_eul_anti_setup = "Защита от подставы под Eul",
		pkp_eul_anti_setup_tip = "Не поднимает себя в обычный Eul, если рядом у врагов готовы станы/подставы под приземление (Chrono, Call, RP, Burrowstrike, Aether Remnant, Resonant Pulse с Аганимом, Hex и т.д.) — предпочитает Blink/Jaunt или Wind Waker.",
		pkp_auto_wand_faerie = "Авто Magic Wand / Faerie Fire",
		pkp_auto_wand_faerie_tip = "Автоматически прожимает стики, Wand, Holy Locket или Faerie Fire при низком HP или перед смертельным уроном, когда Phase Shift на КД.",
		pkp_wand_hp_pct = "Порог HP% для стиков / фейрика",

		-- Additional Settings
		pkp_target_style = "Стиль",
		pkp_target_style_tip = "Фиксированная держит первую цель при удержании комбо; Ближе к курсору переключается свободно.",
		pkp_target_locked = "Фиксированная",
		pkp_target_free = "Ближе к курсору",
		pkp_target_radius = "Радиус поиска",
		pkp_target_radius_tip = "Максимальный радиус поиска цели от курсора.",
		pkp_target_indicator = "Индикатор цели",
		pkp_gear_target_ind = "Настройки индикатора цели",
		pkp_target_ind_size = "Размер кольца",
		pkp_target_ind_alpha = "Прозрачность",
		pkp_target_ind_color = "Цвет кольца",
		pkp_target_tracer = "Трейсер к цели",
		pkp_target_tracer_tip = "Лёгкая полупрозрачная линия от Puck к зафиксированной цели в файте.",
		pkp_target_works_on = "Работает на",
		pkp_target_works_on_tip = "Дополнительные цели для комбо (иллюзии, клоны, медведь).",
		pkp_target_unsafe = "Небезопасный выбор",
		pkp_target_unsafe_tip = "Брать ближайшего к герою врага даже далеко от курсора.",

		pkp_hitrun = "Включено",
		pkp_hitrun_tip = "Смещаться между тычками при удержании комбо по цели.",
		pkp_attack_in_combo = "Атака в комбо",
		pkp_attack_in_combo_tip = "Автоматически добавлять тычки по цели во время комбо.",
		pkp_move_style = "Стиль движения",
		pkp_move_style_tip = "Как двигаться герою при удержании клавиши комбо.",
		pkp_move_enemy = "К цели",
		pkp_move_cursor = "К курсору",
		pkp_move_none = "Не передвигаться",
		pkp_no_target_mode = "Если нет цели",
		pkp_no_target_mode_tip = "Действие при удержании комбо, когда подходящая цель не найдена.",
		pkp_no_target_move = "Переместиться к курсору",
		pkp_no_target_idle = "Не двигаться",
		pkp_keep_distance = "Сохранять дистанцию %",
		pkp_keep_distance_tip = "Процент дальности атаки, который герой старается удерживать при хит-энд-ране.",
		pkp_kiting = "Кайтинг",
		pkp_kiting_tip = "После каждой тычки сразу отходить от цели на откате атаки и снова бить (не зависит от «Сохранять дистанцию %»).",

		pkp_unit_control = "Юниты в комбо",
		pkp_unit_control_tip = "Управлять иллюзиями (Manta / Illusion / Prism) и призывом (Book of the Dead) во время комбо.",
		pkp_unit_types = "Типы юнитов",
		pkp_unit_attack = "Атаковать цель комбо",

		-- Visuals & Badge Strings
		pkp_hud_blink_ready = "БЛИНК ГОТОВ",
		pkp_hud_orb_tag = "ОРБА",
		pkp_hud_escape_orb = "СЕЙВ ОРБА",
		pkp_hud_coil_ready = "ГОТОВ",
		pkp_hud_coil_blink = "BLINK",
		pkp_hud_fj_tp = "ФОНТАН TP",
		pkp_hud_fj_refill = "РЕФИЛЛ -> JAUNT",
		pkp_badge_on = "Вкл",
		pkp_badge_off = "Выкл",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

-- ============================================================================
-- Constants & Complete Item Catalog (Full invoker_pro.lua Parity)
-- ============================================================================
local K = {
	HERO_NAME = "npc_dota_hero_puck",
	HERO_ICON = "panorama/images/heroes/icons/npc_dota_hero_puck_png.vtex_c",
	ORDER_ID = "pkp_cast",
	DB_KEY = "puck_pro",
	VERSION = "v3.8.42",
	UPD_HEAD_API = "https://api.github.com/repos/ro33-it/puck-pro/git/ref/heads/main",
	UPD_MIRRORS = {
		{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/ro33-it/puck-pro/", bust = true },
		{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/ro33-it/puck-pro@", bust = false },
		{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/ro33-it/puck-pro@", bust = false },
		{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/ro33-it/puck-pro@", bust = false },
	},
	UPD_FILE = "puck_pro.lua",
	DUP_GUARD_MIN_VER = { 3, 2, 0 },
	UPD_MIN_BYTES = 50000,
	UPD_CHECK_SEC = 300,
	CHANGELOG = {
		ru = {
			"Фикс Static Remnant (v3.8.42): полностью убран ближний триггер Phase Shift на Static Remnant (удалена секция 2G и трекинг remnant_particles), оставлены только фильтры игнорирования Static Remnant + упреждающий Phase Shift на Ball Lightning + Orchid/Bloodthorn",
		},
		en = {
			"Static Remnant fix (v3.8.42): completely removed Static Remnant Phase Shift triggers from the dodger (removed 2G and remnant_particles tracking), keeping all Static Remnant ignore guards and pre-emptive Ball Lightning + Orchid/Bloodthorn Phase Shift",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v3.8.42",
			ru = {
				"Убран триггер Phase Shift на Static Remnant из доджера скрипта (оставлены фильтры игнорирования и пре-эмптив защита от Ball Lightning + Orchid)",
			},
			en = {
				"Removed Static Remnant Phase Shift triggers from the script dodger (kept ignore guards and pre-emptive Ball Lightning + Orchid Phase Shift)",
			},
		},
		{
			ver = "v3.8.41",
			ru = {
				"Фикс ложного Phase Shift на Static Remnant: фильтрация в линейных/loc-снарядах, классификаторе кастов и исключение привязки частицы Remnant к герою Storm",
			},
			en = {
				"Fixed false Phase Shift on Static Remnant: filtered linear/loc projectiles, cast classifier, and prevented particle tracking from binding to Storm Hero",
			},
		},
		{
			ver = "v3.8.40",
			ru = {
				"Фикс Storm Spirit: трекинг Static Remnant через частицы и thinker-юниты (260 + hull) + расширенный порог и удержание фазы при залёте Storm в Ball Lightning с Orchid/Bloodthorn",
			},
			en = {
				"Storm Spirit fixes: Static Remnant particle + thinker unit tracking (260 + hull) and expanded pre-emptive Phase Shift window/hold vs Ball Lightning + Orchid/Bloodthorn",
			},
		},
		{
			ver = "v3.8.39",
			ru = {
				"Storm Spirit: исключён каст Static Remnant, добавлен пре-эмптив Phase Shift против Ball Lightning + Orchid/Bloodthorn и ближняя защита от юнита Remnant (260 + hull)",
			},
			en = {
				"Storm Spirit: ignored Static Remnant cast, added pre-emptive Phase Shift vs Ball Lightning + Orchid/Bloodthorn, and added close-range Remnant unit dodge (260 + hull)",
			},
		},
		{
			ver = "v3.8.38",
			ru = {
				"Фикс приоритета сидстепа и ping в доджере, очистка мёртвых линейных снарядов, 64-битный has_behavior без защитных обёрток, а также исключение Stifling Dagger (PA) и Sacred Arrow (Mirana) под встроенный доджер Umbrella",
			},
			en = {
				"Fixed sidestep priority & ping lead in Auto Dodge, ghost linear cleanup, 64-bit has_behavior without wrapper guards, and delegated Stifling Dagger & Sacred Arrow to Umbrella's built-in dodger",
			},
		},
		{
			ver = "v3.8.37",
			ru = {
				"Обновлено описание (ToolTip) бинда «Харасс без ульта (Poke Combo)»",
			},
			en = {
				"Updated tooltip description for Harass Without Ult (Poke Combo)",
			},
		},
		{
			ver = "v3.8.36",
			ru = {
				"Фикс Poke Combo без Blink: учёт полной дальности каста + радиуса Waning Rift без лимита 620u",
			},
			en = {
				"Fixed Poke Combo without Blink: uses full Waning Rift cast + AoE reach instead of 620u cap",
			},
		},
		{
			ver = "v3.8.35",
			ru = {
				"Фикс Poke Combo без Blink Dagger: строгая проверка дистанции каста перед запуском цепочки",
			},
			en = {
				"Fixed Poke Combo without Blink Dagger: strict cast-range gate before launching Orb/burst chain",
			},
		},
		{
			ver = "v3.8.34",
			ru = {
				"Фикс Threat-Aware Blink на внешний край (независимо от ui.blink_mode / 700u) и живая проверка BKB / циклона / КД орбы для запрета Blink в Poke Combo",
			},
			en = {
				"Fixed Poke Combo Threat-Aware outer-rim Blink (independent of ui.blink_mode / 700u) and live entity BKB / Cyclone / Orb-CD Blink prevention",
			},
		},
		{
			ver = "v3.8.33",
			ru = {
				"Фикс отсечки 0.35с+ping, диспела Manta/Lotus, цепочки Phase Shift -> Jaunt и жёсткий запрет Blink при КД орбы или в BKB/циклон",
			},
			en = {
				"Fixed 0.35s+ping cutoff, Manta/Lotus dispel, Phase Shift -> Jaunt chain, and strict Blink guard against Orb CD or BKB/Cyclone",
			},
		},
		{
			ver = "v3.8.32",
			ru = {
				"Расширен «Харасс без ульта (Poke Combo)» на базе комбо: без Refresher/Meteor Hammer/Starforge, Сейв-Орба -> Blink -> полный прокаст (Ethereal до Rift/Dagon) -> безусловный Jaunt (0.35с + ping)",
			},
			en = {
				"Expanded Poke Combo on top of unified combo: excluded Refresher/channeling hammers, Safe Orb -> Blink -> full dump (Ethereal before Rift/Dagon) -> no-greed Jaunt (0.35s + ping)",
			},
		},
		{
			ver = "v3.8.31",
			ru = {
				"Добавлен «Харасс без ульта (Poke Combo)» (ui.poke_key): точная копия Клавиши комбо без каста Dream Coil",
			},
			en = {
				"Added Harass Without Ult (Poke Combo, ui.poke_key): exact Combo Key behavior without Dream Coil",
			},
		},
		{
			ver = "v3.8.30",
			ru = {
				"Полное удаление режима «Харасс без ульта (Poke Combo)» и бинда ui.poke_key",
			},
			en = {
				"Completely removed Harass Without Ult (Poke Combo) mode and ui.poke_key bind",
			},
		},
		{
			ver = "v3.8.26",
			ru = {
				"Фикс трекера Illusory Orb при закручивании (Curveball): живой трекинг частицы орбы в реальном времени и прогноз дуги по фактической угловой скорости",
			},
			en = {
				"Fixed Curveball Illusory Orb tracker: real-time particle tracking and live turn-rate arc projection",
			},
		},
		{
			ver = "v3.8.25",
			ru = {
				"Фикс визуала «Трекер летящей Illusory Orb»: реальная траектория орбы (в т.ч. Curveball), единая плоскость ground_z, интерполяция в OnDraw и фикс Render.Circle",
			},
			en = {
				"Fixed Live Illusory Orb Tracker visuals: true Orb & Curveball trajectory, unified ground_z alignment, OnDraw interpolation, and Render.Circle fix",
			},
		},
		{
			ver = "v3.8.24",
			ru = {
				"Фикс дальнего холостого Blink в авто-Coil: при расчёте с Blink убран лишний допуск +c_rad в фильтре целей, из-за которого прыжок срабатывал за 2066–2200u и приземлялся в 1050u от врага",
			},
			en = {
				"Fixed premature Blink landing ~1050u away by tightening Blink+Coil target scan window in compute_best_coil",
			},
		},
		{
			ver = "v3.8.23",
			ru = {
				"Фикс холостого дальнего Blink в авто-Coil: согласован total_r с дальностью Blink+Coil и усилен приоритет ближайшего безопасного внешнего края",
			},
			en = {
				"Synced Blink+Coil reachability and prioritized closest safe outer cast rim in Safe Blink Position",
			},
		},
		{
			ver = "v3.8.21",
			ru = {
				"Запуск «Авто-уход после авто-Coil» ограничен строго наличием хотя бы одной из 6 прописанных угроз",
			},
			en = {
				"Restricted Auto Escape After Auto Coil trigger strictly to the 6 specified threat rules",
			},
		},
		{
			ver = "v3.8.19",
			ru = {
				"Полный учёт всех 6 угроз в «Авто-уход после авто-Coil»: instant_now защита, удержание под БМ+Аганим/Carapace без Циклона, обход зон угроз сейв-орбой и отход от контринициации/перетягиваний",
			},
			en = {
				"Enforced all 6 threat rules inside Auto Escape After Auto Coil: instant_now Phase shield, reflect hold without Cyclone, threat-zone Escape Orb vectoring, and counter/forced-move exit logic",
			},
		},
		{
			ver = "v3.8.18",
			ru = {
				"Учёт 6 типов угроз оставлен строго только внутри «Авто-уход после авто-Coil»",
			},
			en = {
				"Scoped 6-threat checks strictly to Auto Escape After Auto Coil only",
			},
		},
		{
			ver = "v3.8.16",
			ru = {
				"Фикс Back-Hop Waning Rift в авто-Coil (без прыжка в центр) и учёт 6 типов угроз в защите и авто-уходе",
			},
			en = {
				"Fixed Auto-Coil Back-Hop Waning Rift (no center dive) and added 6-threat awareness to Auto-Coil safety & escape",
			},
		},
		{
			ver = "v3.8.15",
			ru = {
				"Авто Dream Coil: 4 независимых тоггла защиты (проверка отхода перед Blink, безопасный внешний край Blink, Back-Hop Waning Rift и авто-уход Orb -> Phase -> Jaunt / Wind Waker / Eul)",
			},
			en = {
				"Auto Dream Coil: 4 independent safety/escape toggles (escape check before Blink, safe outer-edge Blink, Back-Hop Waning Rift & post-Coil auto-escape)",
			},
		},
		{
			ver = "v3.8.14",
			ru = {
				"Фикс Sniper Assassinate (v3.8.14): строгий расчёт подлёта пули даже из тумана войны и игнор захвата/прицела/Шрапнели",
			},
			en = {
				"Sniper Assassinate fix (v3.8.14): strict bullet impact timing even from Fog of War and ignore lock-on/Shrapnel",
			},
		},
		{
			ver = "v3.8.13",
			ru = {
				"Додж Centaur и Sniper (v3.8.13): (1) Centaur Hoof Stomp (0.0 cast point + 0.50с замах на ходу) — добавлен трекер H.register_centaur_stomp (по модификатору windup с точным DieTime, переходу КД и анимации, следуя за Кентавром), больше не жмёт Phase Shift на 0.05с до удара; (2) Centaur Double Edge — радиус расширен до 430u с dir=false и ускорен триггер под быстрые замахи <=0.28с (0.18с); (3) Sniper Assassinate — убран ранний триггер по замаху и дебаффу modifier_sniper_assassinate (добавлен в NON_DODGE_ENEMY_CASTS), теперь Phase Shift жмётся строго перед попаданием летящей пули из OnProjectile",
			},
			en = {
				"Centaur & Sniper dodge fixes (v3.8.13): (1) Centaur Hoof Stomp (0.0 cast point + 0.50s moving windup) — added moving windup tracker H.register_centaur_stomp via windup modifier DieTime, cooldown edge & anim without firing 0.05s early; (2) Centaur Double Edge — expanded to r=430, dir=false with faster 0.72x trigger margin for <=0.28s casts; (3) Sniper Assassinate — stopped firing early on cast windup and crosshair debuff (blacklisted cast windup, removed modifier_sniper_assassinate from DELAYED_DODGE_MODS) so Phase Shift triggers right before bullet impact via OnProjectile",
			},
		},
		{
			ver = "v3.8.12",
			ru = {
				"Усиление против Void Spirit (v3.8.12): добавлен додж 0-cast-point Resonant Pulse (1200 u/s, Аганим-сайленс 1.75с — по расходу заряда/КД и модификатору в H.register_vs_pulse); уточнён радиус Aether Remnant (145u), отключён ложный сайдстеп для него с записью зоны активации в delayed_impacts и particle_hazards; скан слотов врага в Anti-Setup Eul Guard расширен до 0..8 и убран обход защиты в Escape на высоком HP",
			},
			en = {
				"Void Spirit counter-play & Eul Guard fixes (v3.8.12): added 0-cast-point Resonant Pulse dodge (1200 u/s, Scepter 1.75s silence via charge/CD edge & modifier in H.register_vs_pulse); set Aether Remnant radius to 145u, excluded it from Walk Sidestep, and added landing hazard/activation tracking; expanded setup-stun ability scan to slots 0..8 and stopped Escape Step 11 from bypassing Anti-Setup Eul Guard at >25% HP",
			},
		},
		{
			ver = "v3.8.11",
			ru = {
				"Фикс тайминга доджа Sand King Burrowstrike (v3.8.11): ETA теперь считается до передней кромки хитбокса (минус burrow_width + hull, а не до центра Пака), а сам Phase Shift жмётся сразу при появлении направленной волны Burrowstrike (окно <= 0.45с + удержание через волну) — больше не ждёт лишние 0.10–0.15с после прилёта пакета и не пропускает стан",
			},
			en = {
				"Sand King Burrowstrike timing fix (v3.8.11): ETA now measures against the leading hitbox edge (minus burrow_width + hull) instead of Puck center, and triggers Phase Shift immediately when an incoming Burrowstrike is detected (0.45s lead window + wave-pass hold) so packet/particle delay no longer causes late stuns",
			},
		},
		{
			ver = "v3.8.10",
			ru = {
				"Фикс доджа Sand King Burrowstrike (v3.8.10): убрана заморозка cur_pos в lp.live_pos (из-за которой волна рывка стояла на стартовой точке и ETA не опускался до окна Phase Shift), расширена дистанция до cast_range + rad + 60, смягчён angle_ok (0.50, в упор <= 220u без проверки угла) и добавлен троттленный дебаг-лог пропуска",
			},
			en = {
				"Sand King Burrowstrike dodge fix (v3.8.10): removed frozen lp.live_pos initialization/overwrite so wave tracking properly advances at 2000/3000 u/s to trigger Phase Shift when ETA enters lead window; extended range to cast_range + rad + 60, relaxed initial angle_ok to 0.50 (bypassed <= 220u), and added throttled skip diagnostics",
			},
		},
		{
			ver = "v3.8.9",
			ru = {
				"Sand King Burrowstrike (0.0 cast point, 2000/3000 u/s): добавлен трекер линейного рывка (H.register_sk_burrow — по переходу КД, OnModifierCreate, OnParticleCreate и OnLinearProjectileCreate с live-обновлением вектора), радиус 175u в K.LINEAR_PROJ_RADIUS, запрет сайдстепа в H.is_sidestep_linear и расширение радиуса в K.DANGEROUS_AOE_CASTS до 1220u",
				"Void Spirit и ловушка с обычным Eul's Scepter: добавлены void_spirit_aether_remnant, void_spirit_resonant_pulse (при наличии Aghanim's Scepter) и sandking_burrowstrike в защиту Anti-Setup Eul Guard (радиус 1050u); убран безусловный force_eul=true в H.trigger_dodge и H.run_escape 1E/5 (кроме смертельных тычек и критического HP), а state.ww_after_jaunt_until сразу сбрасывается при блокировке обычного Eul",
			},
			en = {
				"Sand King Burrowstrike (0.0 cast point, 2000/3000 u/s): added multi-signal dash tracker (H.register_sk_burrow via cooldown-edge, OnModifierCreate, OnParticleCreate, and OnLinearProjectileCreate with live displacement-vector lock), 175u entry in K.LINEAR_PROJ_RADIUS, sidestep exclusion in H.is_sidestep_linear, and expanded 1220u Scepter range in K.DANGEROUS_AOE_CASTS",
				"Void Spirit stationary self-Eul death trap: added void_spirit_aether_remnant, Aghanim's Scepter void_spirit_resonant_pulse (charge/CD-aware), and sandking_burrowstrike to Anti-Setup Eul Guard (1050u); stopped H.trigger_dodge and H.run_escape 1E/Step 5 from unconditionally bypassing Anti-Setup Eul Guard (except lethal attacks / critical HP), and cleared ww_after_jaunt_until when blocked",
			},
		},
		{
			ver = "v3.8.8",
			ru = {
				"Автоматическое отключение биндов Puck Pro (ui.combo_key, ui.coil_key, ui.escape_key, ui.fountain_jaunt_key, ui.wave_clear_key) в refresh_disabled() и OnUpdate, когда в матче выбран любой герой кроме Puck (K.HERO_NAME); в главном меню и при игре на Puck бинды снова активны",
			},
			en = {
				"Automatically disables Puck Pro keybinds (ui.combo_key, ui.coil_key, ui.escape_key, ui.fountain_jaunt_key, ui.wave_clear_key) via refresh_disabled() and OnUpdate when the local in-game hero does not match K.HERO_NAME (npc_dota_hero_puck); restores them in the main menu and on Puck",
			},
		},
		{
			ver = "v3.8.7",
			ru = {
				"Добавлен крупный красный баннер на пол-экрана «ВЫКЛЮЧИ ОСНОВНОЙ СКРИПТ!» (R.draw_builtin_warning + H.check_builtin_puck_conflict), если одновременно с Puck Pro включён встроенный скрипт Puck в Umbrella",
				"Удалён режим «Харасс без ульта (Poke Combo)» и бинд ui.poke_key из меню и обработчика комбо",
			},
			en = {
				"Added a half-screen red warning banner (R.draw_builtin_warning + H.check_builtin_puck_conflict) whenever Umbrella's built-in Puck script is enabled alongside Puck Pro",
				"Removed the unused Poke / Harass Combo (No Coil) mode and ui.poke_key bind from the menu and combat loop",
			},
		},
		{
			ver = "v3.8.6",
			ru = {
				"Полная поддержка настройки Доты «Прерывание способностей клавишей H/S» (dota_player_channel_requires_halt): скрипт заранее читает ConVar и автоматически нажимает S (DOTA_UNIT_ORDER_STOP) перед любым выходом из Phase Shift",
				"Убрано исключение для Ethereal Jaunt (id ~= 'jaunt') при выходе из Phase Shift — теперь в эскейпе и комбо Пак мгновенно срывает Phase Shift через S и без задержки улетает на сферу (а также на Blink, Orb, Waning Rift, Wind Waker и атаку/движение)",
			},
			en = {
				"Full support for Dota 2 'Channeled Abilities Require Hold/Stop' (dota_player_channel_requires_halt): reads ConVar proactively from frame 0 and sends Stop (S) before breaking Phase Shift instead of waiting for a failed cast timeout",
				"Removed the id ~= 'jaunt' exclusion when breaking Phase Shift — Escape and Combo now reliably send Stop (S) before Ethereal Jaunt, Orb, Blink, Waning Rift, Wind Waker, and move/attack breaks",
			},
		},
		{
			ver = "v3.8.5",
			ru = {
				"Прокаст через Dream Coil (клавиша Coil, например M4): добавлена привязка к курсору (ui.coil_cursor_lock) — H.compute_best_coil и H.execute_best_coil теперь гарантированно цепляют цель ближе к курсору (при захвате соседних врагов рядом с ней) вместо прыжка в другую группу на экране",
				"Комбо (M5): снижен стандартный порог «Экстренный уход при HP%» с 50% до 25% и расширен диапазон до 0%–85% (0% полностью отключает автоматический побег в основном комбо)",
			},
			en = {
				"Dream Coil Combo key (ui.coil_key): added cursor-target anchoring (ui.coil_cursor_lock) in H.compute_best_coil / H.execute_best_coil so Dream Coil prioritizes and locks onto the enemy hero closest to your cursor instead of jumping to another cluster",
				"Main Combo low-HP flee threshold (ui.elusive_exit_hp): lowered default from 50% to 25% and expanded slider range to 0%–85% (0% completely disables emergency HP flee while holding Combo)",
			},
		},
		{
			ver = "v3.8.4",
			ru = {
				"Перехват линейного снаряда Wheel of Wonder (ringmaster_wheel_projectile_linear) в OnLinearProjectileCreate / LinearProjectiles.GetAll: точка падения сразу сохраняется в state.wheel_hazards для разворота без лишнего Phase Shift и без блокировки Impalement Arts (ringmaster_wheel_dagger)",
				"Устранён ложный додж обычных автоатак (base_attack) в OnProjectileLoc, который принимал частицы тычек Пака (puck_base_attack.vpcf) без source за вражеский AoE",
			},
			en = {
				"Intercepts Ringmaster Wheel of Wonder linear projectile (ringmaster_wheel_projectile_linear) in OnLinearProjectileCreate / LinearProjectiles.GetAll into state.wheel_hazards for turn-away without Phase Shift or affecting Impalement Arts (ringmaster_wheel_dagger)",
				"Filtered basic-attack particles (*_base_attack*) out of OnProjectileLoc so sourceless puck_base_attack.vpcf hits are never misclassified as enemy lobbed AoEs",
			},
		},
		{
			ver = "v3.8.3",
			ru = {
				"Wheel of Wonder: точный трекер точки приземления (OnProjectileLoc + стационарный CP0 + тинкер) и короткий поворот на 55u от центра без кружения и убегания из боя",
				"Анти-Шторм Waning Rift: строго ждёт выхода Storm Spirit из неуязвимости Ball Lightning (без фальстарта в замахе/OnModifierDestroy) и сохраняет окно 3.5с, чтобы сразу дать Waning Rift как только он откатится/станет доступен",
				"Powershot и Impalement Arts: добавлены в K.NON_DODGE_ENEMY_CASTS (динамический классификатор больше не жмёт по ним Phase Shift на анимации каста) и уточнён реальный радиус сайдстепа без двойного отступа",
			},
			en = {
				"Wheel of Wonder: accurate stationary landing tracking (OnProjectileLoc + locked ground CP0 + thinker) and compact 55u turn-in-place away from the wheel without spinning in circles or running out of the fight",
				"Anti-Storm Waning Rift: strictly waits for Storm Spirit to exit Ball Lightning invulnerability (no early cast during windup or OnModifierDestroy) and keeps a 3.5s retry window so Waning Rift casts immediately as soon as it becomes usable",
				"Powershot & Impalement Arts: added to K.NON_DODGE_ENEMY_CASTS (stops dynamic classifier from firing Phase Shift on cast animations) and tightened real hitbox sidestep clearance",
			},
		},
		{
			ver = "v3.8.2",
			ru = {
				"Умный отход в сторону (H.try_sidestep_line + выбор в меню Авто Phase Shift) от линейных скиллшотов вроде Windranger Powershot и Ringmaster Impalement Arts: Пак заранее выходит из линии выстрела пешком и не тратит зря Phase Shift",
				"Запрещён авто-каст Dream Coil в Tame The Beasts, Powershot и мелкие ченнелинги (Dream Coil по умолчанию отключён в инструментах авто-сбива + фильтр K.NO_COIL_INTERRUPT_CHANNELS и фикс шага 7B в комбо)",
				"Добавлены отворот от Wheel of Wonder (H.avoid_wheel_of_wonder с защитой от разворота автоатакой в комбо) и мгновенный сайленс Waning Rift по прилёту/замаху Storm Spirit на Ball Lightning (H.run_anti_storm_rift)",
			},
			en = {
				"Smart lateral sidestepping (H.try_sidestep_line + Auto Dodge toggle) for Windranger Powershot, Ringmaster Impalement Arts, and linear skillshots: walks perpendicular out of line instead of wasting Phase Shift, keeping Phase Shift as fallback",
				"Stopped wasting Dream Coil into Tame The Beasts, Powershot, and minor channels (disabled Dream Coil by default in Auto Interrupt tools with migration + K.NO_COIL_INTERRUPT_CHANNELS guard & Combo Step 7B fix)",
				"Added automatic turn-away from Ringmaster Wheel of Wonder (H.avoid_wheel_of_wonder with combo attack-turn protection) and Frame-0 Waning Rift silence on Storm Spirit Ball Lightning initiation/arrival (H.run_anti_storm_rift)",
			},
		},
		{
			ver = "v3.8.1",
			ru = {
				"Расширен радиус доджа Bex Engorge (bex_engorge: 470u в скане каста и 420u в частицах), чтобы ловить каст на дистанции 420–470u с учётом AoE-бонусов",
				"Устранён двойной ордер Phase Shift на Active Bex Shriek (защитный интервал 0.35с в H.trigger_dodge) и добавлена дедупликация повторных частиц (в т.ч. bex_cosmic_horrors в окне 0.40с без подмены на позицию кастера + cp 0/1/2 в OnParticleUpdate)",
				"Добавлены недостающие паттерны имён частиц в K.LINEAR_PROJ_RADIUS: silence_wave (волна Drow Ranger drow_silence_wave.vpcf → 260u), multishot, crypt_swarm и pudge_meathook",
			},
			en = {
				"Expanded Bex Engorge dodge radius (bex_engorge: 470u in cast scan and 420u in particle patterns) to catch 420-470u casts reliably",
				"Eliminated double Phase Shift order spam on Active Bex Shriek (0.35s guard in H.trigger_dodge) and added particle deduplication (0.40s window for bex_cosmic_horrors without falling back to caster origin + controlPoint 0/1/2 in OnParticleUpdate)",
				"Added missing projectile particle patterns to K.LINEAR_PROJ_RADIUS: silence_wave (Drow Ranger drow_silence_wave.vpcf -> 260u), multishot, crypt_swarm, and pudge_meathook",
			},
		},
		{
			ver = "v3.8.0",
			ru = {
				"Усилен Auto Phase Shift Dodger с полной поддержкой нового героя Bex (npc_dota_hero_bex), а также Largo, Kez, Ringmaster и Dawnbreaker: добавлены касты (Cosmic Horrors с отложенным прилётом, Shriek с широким конусом и удержанием в фазе при канале, Howling Mass, Engorge, Tendril / Tendril Strike) и паттерны модификаторов/частиц (включая мгновенный захват Eldritch Grasp)",
				"Добавлен динамический классификатор неизвестных вражеских скиллов (H.classify_enemy_cast) с чёрным списком K.NON_DODGE_ENEMY_CASTS и кэшированием, скан саммонов/вардов (npc_dota_bex_tendril, Stone Form, нейтралы) и адаптивный угол доджа (H.cast_angle_ok) для широких AoE и конусов",
				"Добавлены коллбэки OnProjectileLoc (навесные AoE-снаряды), OnModifierCreate (мгновенные захваты/дебаффы и ауры с 0 cast point) и OnParticleUpdate (уточнение точки взрыва), а также перенесена проверка K.PARTICLE_DODGE_PATTERNS независимо от настроек позиционирования и расширены радиусы линейных волн (K.LINEAR_PROJ_RADIUS)",
			},
			en = {
				"Upgraded Auto Phase Shift Dodger with full support for new hero Bex (npc_dota_hero_bex) plus Largo, Kez, Ringmaster, and Dawnbreaker: explicit casts (Cosmic Horrors delayed landing, Shriek wide cone & channel hold, Howling Mass, Engorge, Tendril / Tendril Strike) and modifier/particle patterns (including instant Eldritch Grasp latch)",
				"Added dynamic unknown-spell classifier (H.classify_enemy_cast) with K.NON_DODGE_ENEMY_CASTS blacklist and memoization, non-hero summon/ward cast scanning (npc_dota_bex_tendril, Stone Form, neutrals), and distance-adaptive facing check (H.cast_angle_ok) for wide AoEs and cones",
				"Added OnProjectileLoc (lobbed ground projectiles), OnModifierCreate (instant-latch debuffs & zero-cast-point enemy auras), and OnParticleUpdate (live impact position updates); decoupled K.PARTICLE_DODGE_PATTERNS from positioning toggles and added wide linear wave radii (K.LINEAR_PROJ_RADIUS)",
			},
		},
		{
			ver = "v3.7.9",
			ru = {
				"Векторная орба (Curveball) в H.cast_order и H.tick_pending_vec_orb: оба ордера (VECTOR_TARGET_POSITION и CAST_POSITION) теперь отправляются с executeFast = false (EF: 0), как в нативном клиенте Dota 2, а задержка между ними увеличена до 0.075с (порог 0.070с при пустой очереди и expire_at 0.45с), чтобы Humanizer не переставлял их местами",
				"Расширена дуга Fountain-Jaunt (H.start_fountain_jaunt): угол закрутки изменён с 2.93 рад (167.9°, ~200u вбок) на 2.20 рад (126.1°, ~768u вбок при длине вектора 950u), таймаут стадии orb в H.run_fountain_jaunt увеличен с 0.35с до 0.45с",
				"Добавлена отладочная строка H.dbg в H.start_fountain_jaunt с фактическими is_vec, raw_behav, ang, cast_pos и vec_end для диагностики ветки Curveball / прямой орбы в debug.log",
			},
			en = {
				"Vector-target Illusory Orb (Curveball) in H.cast_order & H.tick_pending_vec_orb: both orders (VECTOR_TARGET_POSITION and CAST_POSITION) now send with executeFast = false (EF: 0) matching native client orders, with stagger increased to 0.075s (0.070s empty-queue shortcut, 0.45s expire_at) so Humanizer preserves ordering",
				"Widened Fountain-Jaunt Curveball arc (H.start_fountain_jaunt): changed curve angle from 2.93 rad (167.9 deg, ~200u sideways) to 2.20 rad (126.1 deg, ~768u sideways at 950u vector length), and raised Stage 1 orb timeout in H.run_fountain_jaunt from 0.35s to 0.45s",
				"Added H.dbg diagnostic log in H.start_fountain_jaunt printing actual is_vec, raw_behav, ang, cast_pos & vec_end to verify Curveball vs straight-orb branch in debug.log",
			},
		},
		{
			ver = "v3.7.8",
			ru = {
				"Связка elusive_phase_stall теперь работает и при удержании клавиши Combo / Coil Combo (шаг 7H-3 и выход из Phase Shift в шаге 5 H.run_combo), а scepter_coil_first запускает Dream Coil с Аганимом до очереди предметов (уступая только Hex/Abyssal против готовых BKB/Manta)",
				"Исправлены flank_refresher (не сбрасывается на одном кадре тумана или дистанции 1450–1950u, ждёт завершения Jaunt) и reengage_timer для Aegis/WK Reincarnation (кастует Dream Coil / Waning Rift в 0-й тик при удержании Combo даже при наличии другой живой цели рядом)",
				"Добавлен троттленный отладочный трекинг (H.dbg_throttled под Debug Log) для pos_hg_fog, Trees.InRadius (диагностика ошибок/отсутствия API), pos_anti_cluster_rift, pos_threat_spacing, triangle_kite, eul_anti_setup, BKB-expiry [BKB_END] и [SCEPTER_FIRST]",
			},
			en = {
				"elusive_phase_stall now works while holding Combo / Coil Combo (Step 7H-3 and end-of-Phase exit in Step 5 of H.run_combo), and scepter_coil_first fires Aghanim's Scepter Dream Coil ahead of offensive pre-spell items (yielding only to Hex/Abyssal vs ready BKB/Manta)",
				"Fixed flank_refresher (no longer cancels on a single fog frame or 1450-1950u gap, waits cleanly for Jaunt settle) and Aegis/WK Reincarnation reengage_timer (fires frame-0 Dream Coil / Waning Rift while holding Combo even if another live enemy is nearby)",
				"Added throttled Debug Log telemetry (H.dbg_throttled) for pos_hg_fog, Trees.InRadius (API availability/error check), pos_anti_cluster_rift, pos_threat_spacing, triangle_kite, eul_anti_setup, [BKB_END] expiry, and [SCEPTER_FIRST]",
			},
		},
		{
			ver = "v3.7.7",
			ru = {
				"Разделены combo_orb_thrown_at и escape_orb_thrown_at (взаимный сброс флагов во всех запусках орбы + учёт combo_orb_thrown_at в OnLinearProjectileCreate): комбо-орба больше не маскируется под эскейп-орбу, не блокирует Frame-0 Blink / Fallen Sky при нажатии Escape, не триггерит Auto Jaunt в Orb Helper и не подхватывается Poke Combo",
				"Убрана блокировка script.OnUpdate в H.run_auto_dodge при ожидании Phase Shift (return false вместо return true) с защитой от перезаписи pending_cast в try_self_items, try_neutral_saves и run_auto_wand_faerie",
				"Подключена галочка Phase Shift в ui.combo_abilities (отключение в комбо не даёт Auto Dodge уводить Пака в фазу во время Combo / Coil / Poke), исправлено условие раннего выхода в шаге 1D эскейпа (Waning Rift и сейв/инвиз-предметы работают и под угрозой, если Орба/Блинк не откатываются в фазе) и убрана зависимость Auto Coil Break от ui.linkens / ui.escape_items / HUD-фильтров",
			},
			en = {
				"Separated combo_orb_thrown_at and escape_orb_thrown_at (mutual reset across all Orb launchers + added combo_orb_thrown_at to OnLinearProjectileCreate): regular Combo Orbs no longer impersonate Escape Orbs, never block Frame-0 Escape Blink / Fallen Sky, never trigger Orb Helper Escape Auto-Jaunt, and are never hijacked by Poke Combo",
				"Removed script.OnUpdate lockout inside H.run_auto_dodge while pending_cast.id == 'phase' (returns false instead of true), with pending-phase guards in try_self_items, try_neutral_saves & run_auto_wand_faerie to protect incoming Phase Shift",
				"Wired the Phase Shift checkbox in ui.combo_abilities (unchecking skips Phase Shift inside Auto Dodge during Combo / Coil / Poke while keeping Eul/Wind Waker backup), fixed Escape Step 1D early-exit condition (Rift + escape/invis items now trigger under threat unless Orb/Blink come off CD inside Phase Shift), and decoupled Auto Coil Break from ui.linkens / ui.escape_items / HUD toggles",
			},
		},
		{
			ver = "v3.7.6",
			ru = {
				"Исправлен выход из Phase Shift через Blink / Illusory Orb / Waning Rift / Wind Waker / Eul (адаптивный авто-STOP при включённой опции Dota 2 «Для прерывания способностей требуется остановка») + убран ложный MoveTo сразу после нажатия Phase Shift (tick_pending_cast теперь ждёт реального modifier_puck_phase_shift)",
				"Исправлен двойной каст Curveball Illusory Orb под Humanizer: разнесены VECTOR_TARGET_POSITION и CAST_POSITION на 2 тика (H.tick_pending_vec_orb), чтобы Humanizer больше не менял их местами и орба всегда улетала с 1-й попытки",
				"Убран спам Ethereal Jaunt в Orb Helper (проверка pending_cast, кулдаун 0.14с, строгая проверка Ability.IsActivated после 0.40с и сброс state.orb при деактивации Jaunt) и спам Auto Dodge [Phase Shift] по 4 тика подряд",
			},
			en = {
				"Fixed Phase Shift exits via Blink / Illusory Orb / Waning Rift / Wind Waker / Eul (adaptive auto-STOP when Dota 2 'Channelled Abilities Require Hold/Stop' is enabled) + eliminated stray MoveTo right after casting Phase Shift (tick_pending_cast now waits for real modifier_puck_phase_shift)",
				"Fixed Curveball Illusory Orb double-casting under Humanizer: split VECTOR_TARGET_POSITION and CAST_POSITION across 2 ticks (H.tick_pending_vec_orb) so Humanizer never reorders them and Orb fires cleanly on attempt #1",
				"Fixed Ethereal Jaunt spam in Orb Helper (pending_cast guard, 0.14s anti-spam cooldown, strict Ability.IsActivated check after 0.40s & immediate state.orb cleanup) and 4-tick Auto Dodge [Phase Shift] spam",
			},
		},
		{
			ver = "v3.7.5",
			ru = {
				"Crella's Crozier перенесён из атакующих предметов в Защитные / на себя (DEF_ORDER): больше НЕ прожимается в начале комбо и Poke Combo как Veil (не вешает на Пака бесплотность и +30% маг. урона во время прокаста) — работает как защитный сейв по аналогии с Ghost Scepter с защитой Аганим Dream Coil",
				"Исправлен сброс галочек и порядка в «Предметы для эскейпа» (ui.escape_items): Caduceus и Crella's Crozier перенесены в конец списка ESCAPE_ITEMS_ORDER (не сдвигают сохранённый порядок старых 15 предметов) и добавлена одноразовая авто-миграция конфига при загрузке",
				"Надёжный детект новых предметов (Caduceus и Crella's Crozier) в H.get_action_entity, HUD-индикаторах и анализаторе боя по алиасам и подстроке (item_crellas_crozier / crella / crozier, item_caduceus / caduceus) + исправлен второй возврат cid в Post-Jaunt Wind Waker (H.run_combo)",
			},
			en = {
				"Moved Crella's Crozier from Offensive to Defensive / Self Items (DEF_ORDER): no longer fires as an offensive amp in Combo / Poke Combo (no accidental self-ethereal & +30% incoming magic damage mid-burst) — now triggers strictly as a defensive survival item like Ghost Scepter while respecting Aghanim's Scepter Dream Coil",
				"Fixed Escape Items (ui.escape_items) checkbox/order reset: moved Caduceus & Crella's Crozier to the end of ESCAPE_ITEMS_ORDER so saved order for the original 15 items never shifts, plus a one-time persisted config migration on startup",
				"Hardened internal item ID matching for Caduceus & Crella's Crozier across H.get_action_entity, HUD inventory badges, and enemy analyzer (multi-alias + substring fallback) + fixed dropped cid second return in Post-Jaunt Wind Waker (H.run_combo)",
			},
		},
		{
			ver = "v3.7.4",
			ru = {
				"В «Предметы для эскейпа» добавлены Caduceus и Crella's Crozier: (1) Caduceus толкает Пака по взгляду на 600u с мгновенным хилом 200 HP и +20% MS (учтена проверка Leash и разворот под Force, не перебивается Eul); (2) Crella's Crozier (Rite of Rumusque) даёт бесплотность на 4с + кражу скорости передвижения и хила в радиусе 900u",
				"Уточнены параметры предметов по игре: дальность Caduceus 550 (мгновенный Force без скорости снаряда, также добавлен в Авто-разрыв Dream Coil и анализатор вражеских эскейпов), радиус Crella's Crozier 900",
			},
			en = {
				"Added Caduceus & Crella's Crozier to Escape Items: (1) Caduceus self-casts Force (600u push + 200 HP heal + 20% MS buff with Leash & facing guards, respected by Eul bridge); (2) Crella's Crozier (Rite of Rumusque) triggers 4s ethereal form + 900u MS & heal steal when escaping",
				"Updated exact in-game item stats: Caduceus cast range 550 (instant Force, removed projectile speed, added to Auto Coil Break & enemy escape detection), Crella's Crozier radius 900",
			},
		},
		{
			ver = "v3.7.3",
			ru = {
				"Исправлено использование всех 15 предметов в побеге (H.run_escape и H.try_escape_utility_item): (1) убран логический тупик по ok_phase (шаги 10-13), из-за которого при готовом Phase Shift полностью пропускались Force Staff, Hurricane Pike, Disperser, Manta, Lotus, Ghost, Ethereal Blade, BKB, Minotaur Horn, Glimmer, Silver Edge и Shadow Blade; (2) возвращено стабильное срабатывание всех предметов побега при погоне из тумана войны (>1150u -> расширено до 1350u) и при тесте в Demo Hero",
				"(3) Сокращена блокировка после Blink / Jaunt с 1.8с до 0.35с, чтобы удержание Escape не отключало дожим Force Staff / Disperser / Wind Waker / инвиза; (4) летящая атакующая или ручная Орба больше не блокирует мгновенный Blink и Fallen Sky в побеге; (5) добавлен додж мгновенной угрозы через Wind Waker / Eul при КД Phase Shift, фикс обновления снарядов в H.escape_imminent_threat_eta (не зависают на 6с) и silver_edge в K.INSTANT_SELF_ITEMS",
				"Полная проверка всего скрипта: (6) синхронизировано окно ре-энгиджа под конец BKB (0.14с + ping) в H.combo_cast_coil и H.combo_cast_rift с H.run_combo_pro; (7) Poke Combo больше не тратит Blink в активный BKB или циклон; (8) в H.reset_state добавлена очистка item_cast_cd, cached_extra_units и manual_orb_dir, а также nil-защита mp в Post-Jaunt Wind Waker",
			},
			en = {
				"Fixed all 15 Escape Items in H.run_escape & H.try_escape_utility_item: (1) removed the ok_phase deadlock (Steps 10-13) that skipped Force Staff, Hurricane Pike, Disperser, Manta, Lotus, Ghost, Ethereal Blade, BKB, Minotaur Horn, Glimmer, Silver Edge & Shadow Blade whenever Phase Shift was off CD; (2) restored reliable Escape Item activation against fog chasers (expanded near_danger to 1350u) and in Demo Hero",
				"(3) Reduced post-Blink / post-Jaunt lockout from 1.8s to 0.35s so holding Escape smoothly chains Force Staff / Disperser / Wind Waker / invis items; (4) offensive/manual Orbs flying toward enemies no longer block frame-0 Blink & Fallen Sky escape; (5) added Wind Waker / Eul imminent-hit dodge when Phase Shift is on CD, live targeted projectile advancing in H.escape_imminent_threat_eta, and silver_edge in K.INSTANT_SELF_ITEMS",
				"Full script audit fixes: (6) synced BKB-expiry re-engage window (0.14s + ping) inside H.combo_cast_coil & H.combo_cast_rift with H.run_combo_pro; (7) Poke Combo no longer Blinks into active BKB or cyclone; (8) added item_cast_cd, cached_extra_units & manual_orb_dir cleanup to H.reset_state plus mp nil guard in Post-Jaunt Wind Waker",
			},
		},
		{
			ver = "v3.7.2",
			ru = {
				"Умный планировщик побега (Escape Key полностью переработан): (1) убрана задержка ходьбы 0.45с перед кастом — побег срабатывает в 0-й тик и динамически подбирает лучшую связку скиллов и предметов под текущие КД и угрозы; (2) классическая связка Illusory Orb -> мгновенный Phase Shift -> 0-тиковый безопасный Ethereal Jaunt (Пак больше не сидит в Phase Shift 3 секунды без летящей орбы!)",
				"(3) Умная геометрия побега (H.find_best_escape_point и H.cast_smart_escape_orb): перебирает 7 секторов, обходит врагов, вышки, фонтан и наземные AoE, отдавая приоритет прыжкам и орбам через клифы/деревья/хайграунд (для Blink, Fallen Sky, Waning Rift, Orb и полёта в Wind Waker); (4) мостики на откат КД: Phase Shift пережидает 3с КД Блинка (с опциональной страхующей Орбой заранее), а Wind Waker / Eul пережидает КД Блинка/Орбы/Фазы с отлётом через препятствия",
				"(5) Живой сканер угроз прямо во время удержания Escape (снаряды, скиллшоты, замахи, задержанные ульты): при мгновенной угрозе <=0.22с сначала доджит Phase Shift или 0-turn Blink; (6) Waning Rift заранее сайленсит мили-дизейблера в упор и перепрыгивает клифы, Ethereal Jaunt проверяет безопасность точки орбы, а после чистого побега без врагов рядом Пак не сливает оставшиеся сейвы впустую",
			},
			en = {
				"Smart Escape Planner overhaul: (1) eliminated the 0.45s walk-before-cast delay — triggers on frame 0 and dynamically picks the optimal skill + item escape combination for current cooldowns and threats; (2) true pro Illusory Orb -> immediate Phase Shift -> 0-tick safe Ethereal Jaunt (Puck no longer sits motionless in Phase Shift for 3s without an Orb flying!)",
				"(3) Threat & terrain-aware escape solver (H.find_best_escape_point & H.cast_smart_escape_orb): evaluates 7 escape angles avoiding enemies, towers, enemy fountain & ground AoE hazards while prioritizing cliff/tree/high-ground jumps across Blink, Fallen Sky, Waning Rift, Orb & Wind Waker glide; (4) Cooldown bridges: Phase Shift bridges 3s Blink damage CD (with optional pre-Orb safety net) and Wind Waker / Eul bridges Blink/Orb/Phase CD while gliding over terrain",
				"(5) Live threat ETA scanner active during Escape hold (projectiles, skillshots, cast phases, delayed nukes): dodges imminent <=0.22s hits with frame-0 Phase Shift or 0-turn Blink; (6) Waning Rift pre-silences melee disablers & hops cliffs, Ethereal Jaunt verifies Orb landing safety, and post-escape restraint avoids wasting defensive cooldowns once completely safe",
			},
		},
		{
			ver = "v3.7.1",
			ru = {
				"Полный аудит кода и сверка с Dota 2 патч 7.42a: (1) убран удалённый талант 25-го уровня Dream Coil на пробитие BKB (в 7.42a это -30s Dream Coil CD — скрипт больше не тратит Coil в активный BKB); (2) обновлена скорость снаряда Ethereal Blade (1400 -> 1100) для точной синхронизации Dagon/Rift/Linken и фоллбэк урона Shiva's Guard (260 -> 225); (3) длительность Dream Coil читается динамически (5.0 / 5.5 / 6.0с), а Аганим Coil проверяет реальный радиус стрельбы 775u от центра Койла",
				"Критические исправления логики и стабильности: (4) убран фантомный state.orb при срыве каста Illusory Orb станом/сайленсом в H.tick_pending_cast (Poke Combo и Wave Clear больше не прыгают без реальной орбы); (5) nil-защита ListEnabled() в H.try_neutral_saves и H.run_auto_ks, полная очистка state.manual_orb_dir; (6) Flank Refresher теперь проверяет живую цель (<=1450u) и запас маны перед прожимом; (7) учёт Root/Leash в Shift-очереди execute_best_coil и handle_reincarnation_window",
				"Улучшения боя и FPS: (8) Poke Combo теперь использует защитные предметы (Manta/Lotus/BKB для диспела перед Jaunt) и паник-выход на орбу; (9) Pre-Phase Facing сверяет КД Блинка с реальной длительностью текущего уровня Phase Shift (1.0/1.75/2.5/3.25с) и проверяет Root/Leash; (10) исправлено обрезание длительности закрученной комбо-орбы (3.0 -> 3.6с), ускорен выход Scepter Coil в Wind Waker (0.18с + ping), а в refresh_pos_hazards, OnParticleCreate и Back-Hop Rift убраны лишние вызовы API ради стабильного FPS",
			},
			en = {
				"Full code audit & Dota 2 7.42a accuracy pass: (1) removed legacy Lv25 Dream Coil BKB-pierce talent check (replaced by -30s Dream Coil CD in 7.42a so Coil is never wasted into active BKB); (2) updated Ethereal Blade projectile speed (1400 -> 1100) for frame-accurate Dagon/Rift/Linken sync and Shiva's Guard fallback damage (260 -> 225); (3) dynamic Dream Coil duration (5.0 / 5.5 / 6.0s) and true 775u Scepter Coil attack radius",
				"Critical bug & logic fixes: (4) prevented phantom state.orb when Illusory Orb cast is interrupted by stun/silence in H.tick_pending_cast (Poke Combo & Wave Clear no longer dive without a real Orb); (5) nil-safe ListEnabled() in H.try_neutral_saves & H.run_auto_ks and cleared stale state.manual_orb_dir; (6) Flank Refresher now verifies live target (<=1450u) & mana budget before popping; (7) Root/Leash guards in Shift-queued execute_best_coil & handle_reincarnation_window",
				"Combat & FPS upgrades: (8) Poke Combo now uses defensive self/neutral items (Manta/Lotus/BKB dispel before Jaunt) + panic-safe Jaunt exit; (9) Pre-Phase Facing checks real Phase Shift level duration (1.0/1.75/2.5/3.25s) & Root/Leash; (10) fixed curved combo Orb duration cap (3.0 -> 3.6s), tightened Scepter Coil Phase->Wind Waker timing (0.18s + ping), and optimized refresh_pos_hazards, OnParticleCreate & Back-Hop Rift for higher FPS",
			},
		},
		{
			ver = "v3.7.0",
			ru = {
				"Умная позиционка при прокасте: (1) Threat-Aware Blink Landing (12 точек на кольце с обходом врагов, мили-дизейблеров, вышек и наземных AoE: Macropyre, Acid Spray, Static Storm, Arena, Chrono, Black Hole и др.); (2) Абуз хайграунда (HG) и деревьев/тумана для Blink, Back-Hop Rift и Wind Waker; (3) Анти-кластер 1000u для Back-Hop Waning Rift и фланга",
				"(4) Адаптивная дистанция под врагов (>=460u от Axe/Magnus/Slardar/Centaur/LC и др., сближение <330u к Drow Ranger и <390u к Sniper); (5) Предварительный разворот перед Phase Shift под 0.00с Zero-Turn Blink; (6) Треугольный кайт (смена оси фланга на ~120° для Blink, закрученной Орбы и Wind Waker)",
				"Новые боевые функции: (7) Сплит-контроль по второй цели (Hex/Orchid/Bloodthorn в сейверов и контр-инициаторов); (8) Сейф-рефреш с фланга (Jaunt/Blink -> Refresher, с места при 2+ в Coil); (9) Окно ре-энгиджа под BKB / Aegis / Reincarnation (кайт + 0-тиковый Coil/Rift + HUD-таймер); (10) Новая клавиша «Харасс без ульта (Poke Combo)» (сейв-орба -> Blink -> Shiva/Veil + Rift + Dagon -> мгновенный Jaunt)",
			},
			en = {
				"Pro Combat Positioning Engine: (1) Threat-Aware Blink Landing (12-point ring scoring avoiding enemy clusters, melee disablers, towers & ground AoE hazards like Macropyre, Acid Spray, Static Storm, Arena, Chrono, Black Hole); (2) High Ground & Fog/Tree cover abuse across Blink, Back-Hop Rift & Wind Waker; (3) 1000u Anti-Cluster Back-Hop Rift & Flank selection",
				"(4) Adaptive Threat Spacing (>=460u vs ready Axe/Magnus/Slardar/Centaur/LC, close-in <330u vs Drow Ranger & <390u vs Sniper); (5) Pre-Phase Shift Facing Turn for instant 0.00s Zero-Turn Blink exits; (6) Triangle Reposition (~120 deg alternating flank axis across Blink, Curved Orb & Wind Waker)",
				"New Combo Features: (7) Off-Target Split Control (Hex/Orchid/Bloodthorn on nearby enemy savers & counter-initiators); (8) Safe Flank Refresher (Jaunt/Blink to safe flank before Refresher, instant on 2+ Coiled); (9) BKB / Aegis / Reincarnation Re-Engage Timer (flank kite + frame-0 Coil/Rift + HUD countdown); (10) New Poke / Harass Combo hotkey (retreat Orb -> safe Blink -> Shiva/Veil + Rift + Dagon -> instant Jaunt, saves Coil & Refresher)",
			},
		},
		{
			ver = "v3.6.8",
			ru = {
				"Исправлен «Безопасный сплит-пуш (Wave Clear)»: Пак больше НЕ убегает к фонтану при нажатии клавиши — спокойно подходит к пачке крипов (или к курсору, если пачка дальше 1400u), в радиусе Waning Rift кидает сейв-орбу в безопасную сторону (от врагов и вышек), сразу даёт Waning Rift по безопасному краю пачки, при угрозе жмёт Phase Shift и безопасно уходит по Ethereal Jaunt",
				"Исправлен «Фонтан-Jaunt»: убран ранний возврат с фонтана (completely_full при 99% HP/MP через 0.25с и фоллбэк orb_rem = 0.12 при потере трекера орбы через карту) — теперь таймер орбы сохраняется прямо в fountain_jaunt и Ethereal Jaunt всегда срабатывает строго в самом конце орбы (за 0.22с + ping до исчезновения)",
			},
			en = {
				"Fixed Safe Split-Push / Wave Clear: Puck no longer runs back to fountain on keypress — smoothly walks to the creep wave (or cursor if no creeps within 1400u), launches a retreat Orb away from towers/enemies once in Waning Rift range, immediately casts safe-edge Waning Rift on the wave, Phase Shifts if threatened, and safely Ethereal Jaunts out",
				"Fixed Fountain-Jaunt: removed premature return from fountain (0.25s completely_full trigger at 99% HP/MP and 0.12s fallback when Orb drops across the map) — Fountain-Jaunt now preserves its own Orb cast timer and ALWAYS casts Ethereal Jaunt right at the very end of the Orb (0.22s + ping before expiry)",
			},
		},
		{
			ver = "v3.6.7",
			ru = {
				"Аудит под патч Dota 2 7.42 и исправление таймингов: (1) убрано 6-секундное зависание долетевших снарядов без handle в Auto Dodge (теперь не блокируют quick-release, защиту инвиза и автосейвы); (2) защищён активный Phase Shift от срыва в Orb Helper, Wave Clear и при удержании Dream Coil Combo без цели; (3) OnUnitAnimation теперь игнорирует иллюзии врагов и учитывает запас 0.85x под скорость каста",
				"(4) Waning Rift теперь применяется на месте под Root/Leash (наносит урон и Silence в радиусе 400 без прыжка); (5) обновлена формула Ethereal Blade (50 + 100% суммы всех атрибутов кастера и +30% маг. урона), убраны тычки вышек из фарма Puckish, обновлён фоллбэк скорости Illusory Orb (750) и длительность закрученной Curveball-орбы",
				"(6) Hurricane Pike в Auto Coil Break работает под обычным Root, добавлен трекинг modifier_puck_coiled_stun для Аганим Dream Coil, плотный кластер крипов (<=450u) в Wave Clear, проверка безопасности точки в Orb Helper, кэширование tr.has_ready_nuke и убраны лишние World.GetGroundZ в OnDraw",
			},
			en = {
				"Dota 2 7.42 audit & timing fixes: (1) fixed 6-second stuck handle-less projectiles in Auto Dodge (no longer locks quick-release, breaks stealth, or triggers false saves); (2) protected active dodge Phase Shift in Orb Helper, Wave Clear, and empty-target Dream Coil Combo; (3) OnUnitAnimation now ignores enemy illusions and applies 0.85x cast-speed margin",
				"(4) Waning Rift now casts in place under Root/Leash (deals damage & Silence in 400 AoE without teleporting); (5) updated Ethereal Blade formula (50 + 100% caster total attributes & +30% magic vuln), removed towers from Puckish farming, updated Illusory Orb fallback speed to 750 & curved Orb duration",
				"(6) Hurricane Pike in Auto Coil Break works under normal Root, added modifier_puck_coiled_stun tracking for Scepter Coil, densest <=450u creep cluster in Wave Clear, Orb Helper expiry safety guard, cached tr.has_ready_nuke, and removed per-frame World.GetGroundZ calls in OnDraw",
			},
		},
		{
			ver = "v3.6.6",
			ru = {
				"Исправлен «Безопасный сплит-пуш (Wave Clear)»: Illusory Orb больше НЕ кидается вперёд через пачку под вражеский тавер — орба всегда запускается в безопасную сторону отхода (база/лес), и лишь если пачка лежит по пути отхода вне радиуса вышки, проходит через крипов",
				"Добавлена проверка вражеских вышек (<=850u), вражеского фонтана и направления отхода перед Ethereal Jaunt: Пак больше никогда не тпается под вражеский тавер; Waning Rift теперь бьёт крипов с безопасного края пачки, а после отпуша герой отходит назад, а не обратно к вышке",
			},
			en = {
				"Fixed Safe Split-Push / Wave Clear: Illusory Orb no longer fires forward through the creep wave under enemy towers — Orb now launches strictly toward safe retreat (fountain/trees) and only sweeps through creeps when the wave lies along the safe retreat path clear of enemy towers",
				"Added enemy tower (<=850u), enemy fountain, and retreat-direction guards before Ethereal Jaunt so Puck never Jaunts under an enemy tower; Waning Rift now hits creeps from the safe edge of the wave and Puck retreats toward safety instead of walking back into tower range",
			},
		},
		{
			ver = "v3.6.5",
			ru = {
				"Аудит Dota 2 7.37+ (часть 2): (1) обновлена формула Ethereal Blade до актуального патча (+40% маг. урона и 1.5x основного атрибута); (2) H.scan_enemy_casts теперь ловит глобальные и дальние ульты (Zeus Thundergod's Wrath с любой дистанции, Sniper Assassinate до 3400u) с запасом под ускорение каста; (3) в H.run_escape добавлена проверка Leash для Force Staff / Hurricane Pike, учёт DoT-дебаффов для 0-turn Blink и приоритет 0-тикового Wind Waker / Eul на выходе из Phase Shift под угрозой",
				"(4) защита от самоубийственного Emergency HP Jaunt во врага, запрет Ghost Scepter сбивать стрельбу Аганим Dream Coil при высоком HP, проверка проходимости для Shift-queued Waning Rift и учёт недизджойнтабельных снарядов (dodgeable == false) в quick-release; (5) H.run_fountain_jaunt проверяет H.can_cast_action перед Jaunt, унифицирован H.is_hard_disabled во всех функциях, защищён OnModifierDestroy от инвиза/Fountain-Jaunt",
				"(6) кросс-версионный decode_cc_bits с math.floor + bit.rshift/band, nil-защита mp в H.run_combo / combo_build_ctx, обновлён фоллбэк скорости Illusory Orb (651), инвалидация sit_cache после ключевых кастов и кэш H.has_enemy_setup_stun в трекере врагов",
			},
			en = {
				"Dota 2 7.37+ deep audit (Part 2): (1) updated Ethereal Blade formula to current patch (+40% magic amp & 1.5x primary attribute); (2) H.scan_enemy_casts now detects global/long-range casts (Zeus Thundergod's Wrath anywhere, Sniper Assassinate up to 3400u) with cast-speed margin; (3) H.run_escape checks Leash for Force Staff / Hurricane Pike, adds DoT debuff check for Zero-Turn Facing Blink, and prioritizes 0-tick Wind Waker / Eul when exiting Phase Shift under heavy threat",
				"(4) prevented suicidal Emergency HP Jaunt into enemies, stopped Ghost Scepter from disarming Scepter Dream Coil at healthy HP, traversable check for Shift-queued Waning Rift, and non-disjointable projectile (dodgeable == false) hold in quick-release; (5) H.run_fountain_jaunt validates Jaunt via H.can_cast_action, unified H.is_hard_disabled everywhere, guarded OnModifierDestroy against stealth & Fountain-Jaunt",
				"(6) float-safe decode_cc_bits with bit.rshift/band fallback, mp nil guards in H.run_combo / combo_build_ctx, updated Illusory Orb fallback speed to 651, sit_cache invalidation on key casts, and cached setup-stun scan per enemy",
			},
		},
		{
			ver = "v3.6.4",
			ru = {
				"Крупный аудит Dota 2 механик (7.37+) и стабильности: (1) добавлена проверка Root/Leash (MODIFIER_STATE_TETHERED) для Waning Rift, Ethereal Jaunt, Blink, Fallen Sky, Harpoon, Flicker, TP и автодиспелов, а также Taunt/Fear/Nightmare/Command Restricted/Out of Game в H.can_cast_action",
				"(2) устранён фантомный state.orb при отменённой ручной Q и сброс manual_orb_cast_at при касте орбы скриптом; (3) Auto Dodge больше не срывает TP в Fountain-Jaunt, а quick-release учитывает anim_threats, DELAYED_DODGE_MODS и не сбивает Phase Shift под Аганим Dream Coil; (4) execute_best_coil не прерывает активный додж в Phase Shift, исправлена работа keep_phase в Auto Interrupt и Auto KS",
				"(5) адаптивный wait_cap под реальный Turn Rate + пинг, расширен Zero-Turn Facing Blink на все угрозы, защита от nil в find_best_aoe_point и 8 горячих функциях; (6) тайминг выхода из Banish (Astral/Disruption/Snowball) и истечения BKB для Dream Coil/Rift, точный индикатор 3с damage CD Блинка, защита KILLABLE от Enrage/Burrow/Mana Shield и оптимизация FPS (LinearProjectiles, кэш анализатора боя и wave clear, 0 аллокаций в цикле модификаторов)",
			},
			en = {
				"Major Dota 2 (7.37+) mechanics & stability audit: (1) added Root/Leash (MODIFIER_STATE_TETHERED) checks for Waning Rift, Ethereal Jaunt, Blink, Fallen Sky, Harpoon, Flicker, TP & auto-dispels, plus Taunt/Fear/Nightmare/Command Restricted/Out of Game in H.can_cast_action",
				"(2) fixed phantom state.orb on cancelled manual Q and cleared manual_orb_cast_at on script Orb casts; (3) Auto Dodge no longer interrupts Fountain-Jaunt TP channeling, quick-release checks anim_threats + DELAYED_DODGE_MODS and preserves Phase Shift during Scepter Coil; (4) execute_best_coil respects active dodge Phase Shift, fixed keep_phase in Auto Interrupt & Auto KS",
				"(5) Turn-Rate + ping aware wait_cap, expanded Zero-Turn Facing Blink to all threat pools, nil guards in find_best_aoe_point & 8 hot functions; (6) frame-0 Banish (Astral/Disruption/Snowball) & BKB-expiry timing for Coil/Rift, accurate 3s Blink damage-CD badge, Enrage/Burrow/Mana Shield guard in KILLABLE, and FPS optimizations (LinearProjectiles gate, sit/wave caches, zero-alloc modifier bit decode)",
			},
		},
		{
			ver = "v3.6.3",
			ru = {
				"Исправлено отключение Хит-энд-рана в комбо: убран принудительный force_kite = true в H.run_combo_pro (3 вызова) и привязан keep_on к свитчу «Хит-энд-ран → Включено» в H.get_combo_keep_dist",
				"Улучшено возобновление автоатак при выключенном Хит-энд-ране: сброс state.last_atk_target и state.last_attack_at при старте комбо и после каста скиллов, чтобы Пак мгновенно бил цель в комбо без лишних шагов и кайтинга",
			},
			en = {
				"Fixed disabling Hit and Run in Combo: removed hardcoded force_kite = true in H.run_combo_pro (3 call sites) and gated keep_on behind ui.hitrun in H.get_combo_keep_dist",
				"Improved right-click attack resumption with Hit and Run disabled: resets state.last_atk_target and state.last_attack_at on combo start and after spell casts so Puck immediately attacks the combo target without forced kiting",
			},
		},
		{
			ver = "v3.6.2",
			ru = {
				"14 исправлений после повторного глубокого аудита: (1) защита от nil в эскейпе «К курсору» (H.get_escape_target_pos); (2) исправлены баги истинности 0 в Lua для дальности Illusory Orb (H.cast_order), фоллбэка урона Dream Coil в Auto KS и длительности Phase Shift в визуалах; (3) переработан H.can_magic_kill_now — учёт маны, NO_KS_MODS, Linken/Lotus и устранено двойное 1.30x от Ethereal Blade",
				"(4) заменены прямые сравнения == me / ~= me на H.same_entity во всех коллбэках и HUD; (5) добавлена nil-защита data в OnKeyEvent и сохранение Shift-очереди / проверка КД для Blink и Dream Coil в OnPrepareUnitOrders; (6) учтён пинг в ожидании Ethereal Jaunt, сохранён coil_cast_pos в H.cast_order, добавлена проверка <=650u в Auto Coil Break и nil-защита GetRotation / GetAbsOrigin по всему скрипту; (7) обновлены описания меню и вычищен весь мёртвый код",
			},
			en = {
				"14 fixes from senior-level deep audit: (1) nil guard in H.get_escape_target_pos for cursor escape mode; (2) fixed Lua 0-truthiness bugs for Illusory Orb max_distance clamp, Auto KS Dream Coil damage fallback, and Phase Shift visual ring duration; (3) fixed H.can_magic_kill_now — tracks total mana budget, NO_KS_MODS, Linken/Lotus, and prevents double 1.30x Ethereal amp",
				"(4) replaced raw == me / ~= me userdata comparisons with H.same_entity across callbacks and HUD; (5) added data nil guard in OnKeyEvent and preserved Shift-queued Blink/Coil orders in OnPrepareUnitOrders; (6) ping-aware Jaunt pending timeout, centralized coil_cast_pos in H.cast_order, <=650u anchor check in Auto Coil Break, and nil-safe H.get_forward / GetAbsOrigin guards; (7) updated tooltips and removed dead state/ctx/table code",
			},
		},
		{
			ver = "v3.6.1",
			ru = {
				"6 исправлений после глубокого аудита: (1) Безопасный Ethereal Jaunt в Wave Clear — теперь проверяет конечную точку орбы на отсутствие врагов (<=450u), чтобы не прыгнуть во врага; (2) Флаг is_wave_clear теперь проставляется во всех точках трекера орбы; (3) В OnModifierDestroy добавлен учёт клавиши Dream Coil Combo (ui.coil_key) для мгновенного прожима защитных предметов после Phase Shift",
				"(4) Добавлена защита от nil для Input.GetWorldCursorPos() в NPC.MoveTo (Auto Dodge и Dream Coil Combo); (5) Удалён неиспользуемый свитч «Атака Phase Shift с Шардом» из меню; (6) Удалена мёртвая функция H.hold_no_stray_attack",
			},
			en = {
				"6 fixes from deep audit: (1) Safe Ethereal Jaunt in Wave Clear — now verifies Orb endpoint has no nearby enemies (<=450u) before Jaunting; (2) Propagated is_wave_clear flag across all Orb tracker creation sites; (3) OnModifierDestroy now includes Dream Coil Combo key (ui.coil_key) for zero-tick post-Phase Shift defensive items",
				"(4) Added nil guards for Input.GetWorldCursorPos() before NPC.MoveTo (Auto Dodge & Dream Coil Combo); (5) Removed unused Shard Phase Shift Attack menu switch; (6) Removed unused dead function H.hold_no_stray_attack",
			},
		},
		{
			ver = "v3.6.0",
			ru = {
				"Добавлено 7 новых функций: (1) Авто-разрыв Dream Coil через Force Staff / Hurricane Pike / Psychic Headband / Harpoon; (2) Клавиша безопасного сплит-пуша (Wave Clear: Orb -> Rift -> Phase Shift -> Jaunt); (3) Защита от подставы под обычный Eul при наличии вражеских станов рядом; (4) Авто Magic Wand / Magic Stick / Holy Locket / Faerie Fire при низком HP и перед смертельным уроном",
				"(5) Индикатор «УБИВАЮ» над врагами при летальном маг-прокасте; (6) Таймер 3-секундного КД сбитого Blink Dagger под Паком; (7) Умный Puckish на линии — не тратит Phase Shift на тычку, если у врага рядом готов опасный нюк/стан",
			},
			en = {
				"Added 7 new features: (1) Auto Dream Coil Break via Force Staff / Hurricane Pike / Psychic Headband / Harpoon; (2) Safe Split-Push / Wave Clear hotkey (Orb -> Rift -> Phase Shift -> Jaunt); (3) Anti-Setup Eul Guard avoiding stationary self-Eul when nearby enemies have ready setup stuns; (4) Auto Magic Wand / Stick / Holy Locket / Faerie Fire on low HP or before lethal damage",
				"(5) World KILLABLE badge above enemies when ready magic burst is lethal; (6) 3-second Blink Dagger damage-cooldown timer below Puck; (7) Smart Laning Puckish — skips right-click Phase Shift when a nearby enemy has a dangerous nuke/stun off cooldown",
			},
		},
		{
			ver = "v3.5.8",
			ru = {
				"4 исправления логики Wind Waker / Eul и Refresher: (1) post_dump_flank и авто-ветра после Ethereal Jaunt больше не срабатывают в безопасном 1v1 и на добивании (только при угрозе, 1v2+ или под Аганим Coil с запасом времени); (2) scepter_coil_active теперь отслеживает реальный остаток времени Dream Coil (tr.coil_end) и не поднимает в ветра на 2.5с, если Койлу осталось меньше 1.5с; (3) Refresher в комбо перенесён выше прямых ветров и Flank Blink, чтобы второй прокаст не задерживался на 2.5с; (4) Eul / Wind Waker по врагу в комбо оставлен строго для сбития вражеских ченнелингов",
			"Исправлены поля трекера врагов (tr.hp_pct для авто-Jaunt догона и tr.is_casting для реакции на касты врагов) и удалён неиспользуемый код в H.combo_handle_phase",
			},
			en = {
				"4 Wind Waker / Eul & Refresher logic fixes: (1) post_dump_flank and post-Jaunt self Wind Waker / Eul no longer trigger in safe 1v1 or on lethal finishes (only under real threat, 1v2+, or active Scepter Coil with remaining duration); (2) scepter_coil_active now tracks real remaining Dream Coil duration (tr.coil_end) and never self-cyclones for 2.5s when <1.5s of Coil remains; (3) Refresher in combo now executes before direct self-cyclone & Flank Blink so Round 2 is never delayed by 2.5s; (4) enemy-targeted Eul / Wind Waker in combo is now strictly reserved for interrupting enemy channels",
			"Fixed enemy tracker fields (tr.hp_pct for Auto-Jaunt Chase and tr.is_casting for enemy cast detection) and removed unused dead code in H.combo_handle_phase",
			},
		},
		{
			ver = "v3.5.6",
			ru = {
				"Переработана логика Phase Shift в комбо: убраны все проактивные касты Phase Shift во время комбо (под Scepter Coil, при сближении в мили, на низком HP без угрозы, под Орбу и Shard-тап) — теперь во время комбо Phase Shift используется СТРОГО для доджа реальных угроз (снаряды скиллов, скиллшоты, опасные AoE-касты, смертельные тычки) и сразу выходит обратно в прокаст после уворота",
			},
			en = {
				"Reworked Phase Shift logic in Combo: removed all proactive Phase Shift casts during combo (Scepter Coil stall, melee proximity, generic low HP without threat, Orb bridge, and Shard tap) — Phase Shift during combo now triggers STRICTLY to dodge real incoming threats (spell projectiles, skillshots, dangerous AoE casts, lethal attacks) and immediately resumes the combo after dodging",
			},
		},
		{
			ver = "v3.5.5",
			ru = {
				"Исправлены 4 проблемы: (1) Refresher больше не прожимается в одну цель, если не был использован Dream Coil; (2) авто-додж Puckish, быстрый выход из Phase Shift и Mana Draught больше не сбивают авто-денай и ластхит; (3) ручная Illusory Orb (Q) теперь надёжно помечается как ручная (в т.ч. в OnLinearProjectileCreate и update_orb_tracker) и скрипт больше не телепортируется на неё через Ethereal Jaunt; (4) улучшен тайминг Waning Rift — ждёт прилёта Ethereal Blade, не перекрывает активный Hex/стан/сайленс и не прыгает раньше мгновенного контроля",
			},
			en = {
				"4 fixes: (1) Refresher no longer triggers on a single target unless Dream Coil was cast; (2) Puckish dodge, Phase Shift quick-release, and Mana Draught no longer interrupt auto-deny/lasthit attacks; (3) manually cast Illusory Orb (Q) is now reliably tracked as manual (including OnLinearProjectileCreate & update_orb_tracker) and never auto-Jaunted; (4) improved Waning Rift timing — waits for Ethereal Blade impact, avoids overlapping active Hex/stun/silence, and yields to instant CC",
			},
		},
		{
			ver = "v3.5.4",
			ru = {
				"Починено срабатывание защитных предметов (Glimmer Cape, Ghost Scepter и др.): убран слишком жёсткий порог HP<=45% — теперь включённый Glimmer Cape стабильно прожимается в комбо (в бою <=850u / при угрозе / сразу после Phase Shift) и вне комбо при атаке/угрозе, а Ghost Scepter срабатывает при атаке врага вблизи или просадке HP",
			},
			en = {
				"Fixed defensive items triggering (Glimmer Cape, Ghost Scepter, etc.): removed overly strict HP<=45% gate — enabled Glimmer Cape now reliably triggers in combo (<=850u / threat / instant post-Phase Shift) and outside combo under attack/threat, and Ghost Scepter triggers when attacked nearby or on low HP",
			},
		},
		{
			ver = "v3.5.3",
			ru = {
				"Увеличена дистанция срабатывания Ethereal Jaunt в комбо: теперь Пак даёт орбе отлететь чуть дальше от цели (~600u+ от врага и >=380u от Пака вместо 420u/240u), прежде чем прыгнуть на неё и подняться в Wind Waker / Eul",
			},
			en = {
				"Increased Ethereal Jaunt flank distance in Combo: Puck now lets the curved Orb travel farther from the target (~600u+ from enemy and >=380u from Puck instead of 420u/240u) before Jaunting and casting Wind Waker / Eul",
			},
		},
		{
			ver = "v3.5.2",
			ru = {
				"Убрана отдельная клавиша «Комбо через Ветра (на себя)» — связка Wind Waker / Eul перенесена прямо в основной про-прокаст: после Ethereal Jaunt (из Phase Shift или напрямую) Пак мгновенно поднимает себя в Wind Waker (с отлётом на фланг) или Eul!",
			},
			en = {
				"Removed the separate Wind Waker Self-Combo keybind and merged Wind Waker / Eul directly into the main Pro Combo: right after Ethereal Jaunt (from Phase Shift or directly), Puck instantly self-casts Wind Waker (gliding to a flank) or Eul!",
			},
		},
		{
			ver = "v3.5.1",
			ru = {
				"Аудит и исправление 5 багов: (1) починена максимальная закрутка Curveball Illusory Orb для макс. урона (широкая дуга 100°, vec_len 740–880u через цель на фланг вместо короткого вектора назад); (2) починен Ethereal Jaunt в основном комбо — убран IsHidden(jaunt) в update_orb_tracker, который сбрасывал state.orb на 0.45s, и убран запрет Jaunt за 680u Койла; (3) исправлен H.is_hero_channelling (если GetChannellingAbility возвращал nil во время Phase Shift, он блокировал выход из фазы через Jaunt/Blink/Wind Waker!); (4) добавлен фоллбэк bit.band в H.has_behavior; (5) комбо стабильно крутит Burst → Макс. закрученная Orb → Phase Shift → 0-tick Ethereal Jaunt на фланг!",
			},
			en = {
				"Full script bug audit & 5 fixes: (1) fixed max-damage Curveball Illusory Orb geometry (wide 100-deg curve, vec_len 740-880u sweeping through target to flank instead of short backward vector); (2) fixed Ethereal Jaunt not firing in main combo — removed IsHidden(jaunt) in update_orb_tracker that wiped state.orb at 0.45s and removed restrictive 680u Coil Jaunt cap; (3) fixed H.is_hero_channelling bug where nil GetChannellingAbility during Phase Shift blocked Phase Shift Jaunt/Blink/Wind Waker exits; (4) added bit.band fallback in H.has_behavior; (5) reliable Burst -> Max-Curve Orb -> Phase Shift -> 0-tick Ethereal Jaunt flank loop!",
			},
		},
		{
			ver = "v3.5.0",
			ru = {
				"Про-комбо с умным разделением кулдаунов (Staggered Pro Loop): Пак больше НЕ сливает все 5 кнопок разом в первую секунду — на врыве даёт Blink → Контроль/Ампы → Coil → Back-Hop Rift и бьёт/кайтит, пока враг в сайленсе/хексе, а Illusory Orb + Phase Shift включает ровно под окончание контроля, контр-атаку врага, 1v2+, добивание или Аганим Coil, выходя через 0-tick Jaunt / Flank Blink уже с почти откатившимися спеллами!",
			},
			en = {
				"Staggered Pro Puck Combo Loop: Puck no longer dumps all 5 cooldowns in the first second — engages with Blink -> Control/Amps -> Coil -> Back-Hop Rift and hit-and-kites while the target is silenced/hexed, then fires Curved Illusory Orb -> Phase Shift right as CC ends, on counter-threat, 1v2+, kill finish, or Scepter Coil, exiting via 0-tick Jaunt / Flank Blink with cooldowns already staggered!",
			},
		},
		{
			ver = "v3.4.9",
			ru = {
				"Починена выживаемость основного комбо: после отдачи прокаста (Coil/Rift/Orb) Пак больше НЕ стоит голым под врагами — сразу уходит в Phase Shift (не выпрыгивает раньше времени на 0.38s!), пережидает контр-инициацию/КД Блинка и вылетает через 0-tick Ethereal Jaunt по закрученной орбе или Flank Blink (~820u), а при врыве держит безопасную дистанцию 320–380u",
			},
			en = {
				"Fixed main combo post-burst survival: after dumping spells (Coil/Rift/Orb), Puck no longer stands naked taking damage — reliably enters Phase Shift (no premature 0.38s early cancel!), waits out counter-initiation/Blink CD, and exits via 0-tick Curved Orb Jaunt or Flank Blink (~820u), with safer 320–380u Blink engage spacing",
			},
		},
		{
			ver = "v3.4.8",
			ru = {
				"Починена «Аганим Coil: связка Wind Waker / Eul» в комбо и в автоиспользовании: убрана блокировка ручной паузой (is_manual_paused) и привязкой к Auto Coil/Auto Dodge при активном Аганим Dream Coil, добавлена проверка item_ultimate_scepter и починен пропуск при выключенном Phase Shift в способностях комбо",
			},
			en = {
				"Fixed Scepter Coil: Wind Waker / Eul Bridge in both Combo and Auto Usage: removed manual-pause and Auto Coil/Auto Dodge gating while Scepter Dream Coil is live, added item_ultimate_scepter fallback check, and fixed skip when Phase Shift is unchecked in Combo Abilities",
			},
		},
		{
			ver = "v3.4.7",
			ru = {
				"Исправлен Ethereal Jaunt «под цель» в обычном комбо: «Авто-Jaunt для догона» больше НЕ прыгает в упор под врага на средней дистанции (650–1000u) — срабатывает только для добивания реально убегающей лоу-ХП цели дальше 1050u без лишних врагов рядом",
			},
			en = {
				"Fixed Ethereal Jaunt teleporting directly under the target in normal Combo: Auto Jaunt to Chase no longer dives into melee at normal 650-1000u fight range — only triggers to finish a fleeing low-HP target beyond 1050u when safe",
			},
		},
		{
			ver = "v3.4.6",
			ru = {
				"Исправлен мгновенный Ethereal Jaunt сразу после броска Illusory Orb в основном комбо (H.run_combo_pro и Phase Shift): добавлена обязательная проверка минимального времени полёта (>=0.55с) и дистанции орбы (>=280u), чтобы Пак никогда не прыгал на орбу на месте",
			},
			en = {
				"Fixed instant Ethereal Jaunt right after casting Illusory Orb in main Combo (H.run_combo_pro and Phase Shift): added minimum Orb flight age (>=0.55s) and travel distance (>=280u) guards so Puck never Jaunts in place",
			},
		},
		{
			ver = "v3.4.5",
			ru = {
				"Оптимизация FPS в рендере и OnUpdate: убраны сотни вызовов World.GetGroundZ за кадр в 3D-кольцах, добавлено кэширование cos/sin-таблиц и Render.TextSize, отсечение внеэкранных колец до проекции, троттлинг расчёта лучшего Dream Coil (0.08с вне клавиши) и пропуск LinearProjectiles.GetAll() без активной орбы",
			},
			en = {
				"Major FPS optimization in OnDraw and OnUpdate: eliminated hundreds of per-frame World.GetGroundZ calls in 3D rings, added cached cos/sin LUTs and Render.TextSize cache, off-screen ring culling before projection, 0.08s idle throttling on Best Dream Coil search, and skipped LinearProjectiles.GetAll() when no Orb is active",
			},
		},
		{
			ver = "v3.4.4",
			ru = {
				"Комбо через Ветра (на себя): Ethereal Jaunt теперь прожимается на оптимальной боевой дистанции (~420–660u от противника, больше не улетает далеко на край орбы!) с мгновенным Wind Waker / Eul сразу после Jaunt",
				"Фонтан-Jaunt: исправлен ранний возврат с фонтана (OnLinearProjectileCreate занижал длительность 168° Curveball-орбы до 3.7–4.4с вместо реальных ~5.0–5.2с) — теперь Пак хилится на фонтане до самого конца орбы (~4.8с) и восстанавливает максимум HP/MP!",
			},
			en = {
				"Wind Waker / Eul Self-Combo: Ethereal Jaunt now triggers at optimal combat-flank distance (~420-660u from the enemy instead of letting the Orb drift far away!) followed by instant Self Wind Waker / Eul",
				"Fountain-Jaunt: fixed early return from fountain (OnLinearProjectileCreate underestimated the 168-degree Curveball Orb duration at 3.7-4.4s instead of ~5.0-5.2s) — Puck now heals on fountain all the way to the very end of the Orb (~4.8s) for maximum HP/MP!",
			},
		},
		{
			ver = "v3.4.3",
			ru = {
				"Исправлено «Комбо через Ветра (на себя)»: убран мгновенный Ethereal Jaunt сразу после броска Illusory Orb (из-за триггера danger_close и раннего выхода 0.45с из Phase Shift) — теперь орба нормально долетает по дуге, после чего идёт чёткий Ethereal Jaunt -> Wind Waker / Eul на себя",
				"Фонтан-Jaunt теперь остаётся на фонтане максимально долго до самого конца орбы (за 0.18с + ping до исчезновения), чтобы восстановить максимум HP/MP и Bottle (ранний возврат только при полных 99%+ HP/MP и полном Bottle)",
			},
			en = {
				"Fixed Wind Waker / Eul Self-Combo: removed instant Ethereal Jaunt right after casting Illusory Orb (caused by danger_close and early 0.45s Phase Shift exit) — Orb now flies out cleanly before Ethereal Jaunt -> instant Self Wind Waker / Eul",
				"Fountain-Jaunt now stays on fountain healing until the very end of the Orb (0.18s + ping before expiry) for maximum HP/MP & Bottle regen (early return only once already at 99%+ HP/MP and full Bottle)",
			},
		},
		{
			ver = "v3.4.2",
			ru = {
				"Улучшен Фонтан-Jaunt (TP + Рефилл Орбой): теперь кидает Illusory Orb в сторону фонтана и закручивает Curveball в полную 168° U-петлю (до ~4.6–5.2с полёта), чтобы стабильно успевать сделать 3с TP, получить ауру фонтана + Bottle и вернуться по Ethereal Jaunt",
				"Комбо через Ветра (на себя): ветра теперь прожимаются строго сразу после Ethereal Jaunt (полный прокаст -> Phase Shift -> Ethereal Jaunt -> мгновенный Wind Waker / Eul на себя)",
			},
			en = {
				"Improved Fountain-Jaunt (TP + Orb Refill): now throws Illusory Orb toward your fountain with a sharp 168-degree Curveball U-loop (~4.6-5.2s duration) so 3s TP + fountain aura & Bottle refill + Ethereal Jaunt return always complete cleanly",
				"Wind Waker / Eul Self-Combo: now triggers self-cyclone immediately after Ethereal Jaunt (Full Burst -> Phase Shift -> Ethereal Jaunt -> instant Self Wind Waker / Eul)",
			},
		},
		{
			ver = "v3.4.1",
			ru = {
				"Полностью переработано «Комбо через Ветра (на себя)» с нуля (отдельный движок H.run_combo_windwaker): чёткая связка — полный прокаст (Blink -> Ампы/Контроль -> Dream Coil -> Waning Rift -> Orb -> Dagon) -> Phase Shift -> Ethereal Jaunt -> мгновенный Wind Waker (с отлётом на фланг) / Eul на себя -> 2-й круг на приземлении",
				"Починен Фонтан-Jaunt: теперь кидает Illusory Orb строго в сторону фонтана (макс. широкая дуга Curveball до ~4.5–5с или полная прямая 3.55с), исправлен преждевременный переход в refill до старта TP (в т.ч. в Demo Hero), добавлен трекинг modifier_teleporting и гарантированный Ethereal Jaunt сразу после получения ауры фонтана и рефилла Bottle",
				"Починен Ghost Scepter в эскейпе и добавлен Ethereal Blade на себя в «Предметы для эскейпа»",
				"Разделены Silver Edge и Shadow Blade в эскейпе и добавлена защита инвиза (H.is_stealth_protected): после активации Silver Edge / Shadow Blade / Glimmer скрипт больше НЕ сбивает собственный инвиз скиллами, предметами или авто-Jaunt (пока враг не раскроет Dust / True Sight)",
			},
			en = {
				"Rebuilt Wind Waker / Eul Self-Combo from scratch (dedicated H.run_combo_windwaker): clean sequence — full burst (Blink -> Amps/CC -> Dream Coil -> Waning Rift -> Orb -> Dagon) -> Phase Shift -> Ethereal Jaunt -> instant Self Wind Waker (gliding on combat flank) / Eul -> Round 2 on landing",
				"Fixed Fountain-Jaunt: now throws Illusory Orb strictly toward your fountain (full-range Curveball arc up to ~4.5-5s or full 3.55s straight Orb), fixed premature refill trigger before TP starts (including Demo Hero), added modifier_teleporting tracking and guaranteed Ethereal Jaunt right after fountain aura & Bottle refill",
				"Fixed Ghost Scepter in Escape and added self-cast Ethereal Blade to Escape Items",
				"Split Silver Edge and Shadow Blade into separate Escape Items and added stealth protection (H.is_stealth_protected): after popping Silver Edge / Shadow Blade / Glimmer, Puck NEVER breaks its own invisibility with spells, items, or auto-Jaunt unless revealed by Dust / True Sight",
			},
		},
		{
			ver = "v3.4.0",
			ru = {
				"Добавлен Фонтан-Jaunt (TP + Рефилл Орбой) по отдельной клавише: кидает длинную закрученную Illusory Orb (Curveball ~4.5с), мгновенно делает TP на фонтан (TP Scroll / Boots of Travel), пьёт Bottle и за 0.15с до конца орбы сам жмёт Ethereal Jaunt обратно с полным HP/MP и Bottle + живой HUD-таймер",
				"Добавлена отдельная клавиша «Комбо через Ветра (на себя)»: полный про-прокаст + гарантированная связка Phase Shift -> Wind Waker (с отлётом на фланг) / Eul на себя (работает даже без Аганима!)",
				"Укорочена сейв-орба в комбо с ~3.7с до 3.0с и уменьшен размах дуги: орба больше не улетает слишком далеко от драки",
				"Очищены и полностью починены «Предметы для эскейпа»: убраны лишние/неактуальные для Пака предметы (Flicker, Psychic Headband, Ash Legion Shield, Idol of Scree'Auk, Phase Boots), исправлена блокировка предметов при активной орбе/Phase Shift, жёсткие пороги HP и развороты для Force Staff / Hurricane Pike / Disperser / Manta / Lotus / Glimmer / Shadow Blade / Ghost / BKB / Minotaur Horn",
				"Убраны белые точки на врагах/центрах в визуалах и добавлено отсечение миникарты, чтобы визуалы никогда не рисовались поверх миникарты",
			},
			en = {
				"Added Fountain-Jaunt (TP + Orb Refill) on a dedicated hotkey: throws a long Curveball Illusory Orb (~4.5s window), immediately TPs to fountain (TP Scroll / BoT), sips Bottle while healing, and auto-casts Ethereal Jaunt 0.15s before Orb expires with a live HUD countdown pill",
				"Added dedicated Wind Waker / Eul Self-Combo hotkey: runs full Pro Combo burst and ALWAYS chains Phase Shift -> Self Wind Waker (gliding on combat flank) / Eul even without Aghanim's Scepter",
				"Shortened Combo Safe/Curved Orb duration from ~3.7s to 3.0s with tighter arc geometry so it never flies too far from the fight",
				"Cleaned & fixed all Escape Items: pruned non-Puck items (Flicker, Psychic Headband, Ash Legion Shield, Idol of Scree'Auk, Phase Boots) and fixed activation logic for Force Staff, Hurricane Pike, Disperser, Manta, Lotus, Glimmer, Shadow Blade, Ghost, BKB, Minotaur Horn, Wind Waker, Eul & Fallen Sky",
				"Removed white enemy/center dots in visuals and added minimap region culling so world visuals never bleed onto the minimap",
			},
		},
		{
			ver = "v3.3.4",
			ru = {
				"Добавлен «поводок» вокруг Dream Coil: пока на цели висит Coil (при HP выше порога), Пак больше НЕ убегает далеко — держит боевую дистанцию ~480–520u в кайтинге, полёте Wind Waker, фланговом Blink и закрученной орбе, а Jaunt не улетает дальше 660u от цели",
				"Переработана логика Phase Shift в комбо: больше НЕ уходит бездумно в Phase Shift сразу после броска Illusory Orb — жмёт Phase Shift только под реальную угрозу (враг бьёт/кастует/вплотную/2+ врага), под связку Аганим Dream Coil или на лоу HP, и сам выходит раньше, если угроза прошла",
			},
			en = {
				"Added Dream Coil combat leash: while Dream Coil is active (and HP is healthy), Puck stays in ~480-520u attack/spell range during kiting, Wind Waker gliding, flank Blink, and curved Orb, and never Jaunts >660u away from the coiled target",
				"Reworked Phase Shift logic in combo: no longer blindly enters Phase Shift right after casting Illusory Orb — triggers only on real threat (enemy attacking/casting/melee/2+ enemies), Aghanim's Scepter Dream Coil bridge, or low HP, and exits early once danger clears",
			},
		},
		{
			ver = "v3.3.3",
			ru = {
				"«Аганим Coil: связка Wind Waker / Eul» теперь работает и в Автоиспользовании: после Авто Dream Coil (или ручного Аганим Coil + Авто Phase Shift) скрипт сам прожимает Phase Shift -> Wind Waker (с отлётом на фланг!) / Eul, пока Аганим Coil расстреливает врагов",
				"Защита Авто-сбива: во время активного Аганим Dream Coil не тратит Wind Waker / Eul на врага, сохраняя его для связки на себя",
				"Обновлён README.md под все последние функции (единый про-прокаст, закручивание Curveball, кайтинг, визуалы, автообновление)",
			},
			en = {
				"Scepter Coil Wind Waker / Eul Bridge now works in Auto Usage too: after Auto Dream Coil (or manual Scepter Coil + Auto Phase Shift), automatically chains Phase Shift -> self Wind Waker (gliding to a flank!) / Eul while Scepter Coil rapid-fires",
				"Auto Interrupt guard: reserves Wind Waker / Eul during active Scepter Dream Coil so it is never wasted on enemies",
				"Updated README.md for all latest features (unified Pro Combo, Curveball orb-curving, kiting, visuals, live updater)",
			},
		},
		{
			ver = "v3.3.2",
			ru = {
				"Исправлена «Аганим Coil: связка Wind Waker / Eul»: теперь ветра на себя даются СТРОГО во время активного Аганим Dream Coil (приоритет #1 в конце Phase Shift или сразу после прокаста, с отлётом на фланг на Wind Waker, пока ульта расстреливает врагов) и НИКОГДА не тратятся просто так без Аганим Coil",
				"Усилен детект Аганима (Scepter + Aghanim's Blessing) и активного Dream Coil (модификатор + таймер каста)",
			},
			en = {
				"Fixed Scepter Coil Wind Waker / Eul Bridge: self-casts cyclone STRICTLY during active Aghanim's Scepter Dream Coil (Priority #1 at end of Phase Shift or right after burst, gliding to a flank while Scepter Coil rapid-fires) and NEVER wastes Wind Waker / Eul outside Scepter Coil",
				"Hardened Aghanim's Scepter detection (Scepter + Blessing) and live Dream Coil tracking (modifier + cast timer fallback)",
			},
		},
		{
			ver = "v3.3.1",
			ru = {
				"Исправлена логика «Связка Wind Waker / Eul»: больше НЕ кидает ветра на врага и НЕ жмёт их просто посреди прокаста — строго поднимает СЕБЯ в конце Phase Shift (с отлётом на фланг под Аганим Coil) или при реальном сближении врага вплотную (<=350u)",
			},
			en = {
				"Fixed Wind Waker / Eul Bridge: no longer casts cyclone on enemies or triggers randomly mid-combo — strictly self-casts at the end of Phase Shift (gliding to a flank during Scepter Coil) or when an enemy closes into melee (<=350u)",
			},
		},
		{
			ver = "v3.3.0",
			ru = {
				"Объединены «Фулл урон» и «Фулл сейф» в единый идеальный про-прокаст на базе сейфовой логики каста: максимум урона (Ethereal перед скиллами, Scepter Coil, Refresher R2, Shard, Dagon, закрученный Curveball Орб) + неуловимый про-кайт и увороты",
				"Исправлена связка Wind Waker / Eul: убран баг таймера Phase Shift (2.95с обрезал окно 0.28с!), расширена дистанция срабатывания и исправлен полёт в Wind Waker (учитывает реальный модификатор modifier_eul_cyclone)",
				"Убран лишний переключатель режимов комбо — все 8 настроек про-прокаста удобно вынесены в шестерёнку на «Клавише комбо»",
			},
			en = {
				"Unified Full Damage and Full Safe into one Pro Combo built on the Full Safe cast/kite engine: full damage (Ethereal Before Spells, Scepter Coil, Refresher R2, Shard, Dagon, Curveball Orb) + untouchable pro kiting & dodging",
				"Fixed Wind Waker / Eul Bridge: resolved Phase Shift timer bug (2.95s cap exited at 0.30s before the 0.28s Wind Waker window!), expanded trigger range, and fixed Wind Waker gliding on modifier_eul_cyclone",
				"Removed redundant Combo Mode dropdown — all 8 Pro Combo settings now live cleanly in the gear on Combo Key",
			},
		},
		{
			ver = "v3.2.9",
			ru = {
				"Полностью переработана концепция «Фулл сейф»: больше НЕ убегает на фонтан — держит врага на расстоянии, непрерывно наносит урон и противно кайтит/уворачивается (убрана настройка «не бежать обратно»)",
				"Добавлено закручивание Illusory Orb (Curveball): в «Фулл сейф» орба бьёт врага и закручивается дугой на безопасный фланг (живёт до ~4.6с, всегда успевает прожать Ethereal Jaunt после Phase Shift); в «Фулл урон» орба закручивается вокруг цели / во второго врага для макс. урона",
				"Строгое и независимое соблюдение всех настроек «Фулл сейф»: отскок Waning Rift, Phase Shift перед уходом, авто-уход Jaunt/Blink, экстренный уход при HP <= X% и связка Wind Waker / Eul",
			},
			en = {
				"Completely rebuilt Full Safe into true pro kite & harass: stops running to fountain — keeps enemies at range, deals continuous damage, dodges, and repositions around the fight (removed Hold Distance After Exit)",
				"Added real Curveball Illusory Orb vector-curving: Full Safe curves Orb through the target onto a safe flank (longer flight so Ethereal Jaunt always lands after Phase Shift); Full Damage curves Orb around the target or into a 2nd enemy for max damage",
				"Strict, independent adherence to every Full Safe setting: Waning Rift Back-Hop, Phase Shift Before Exit, Auto Reposition (Jaunt/Blink), Emergency Save HP%, and Wind Waker / Eul Bridge",
			},
		},
		{
			ver = "v3.2.8",
			ru = {
				"Исправлены все 9 настроек режимов комбо (Урон и Сейф): Ethereal перед скиллами, приоритет Dream Coil с Аганимом, придерживание Ethereal под Scepter Coil, Phase Shift перед уходом, авто-уход, экстренный уход по HP%, связка Wind Waker/Eul, отскок Waning Rift и запрет бежать обратно",
				"Добавлен трекинг safe_used (Фулл сейф делает 1 чёткий прокаст и сразу уходит даже в Free Spells) и защита от сброса cooldown при пропаже цели после Jaunt/Blink",
				"Добавлен гистерезис в Кайтинг (65–95u) для полностью плавного отхода без микро-дёрганий",
			},
			en = {
				"Fixed all 9 Combo Mode Settings (Damage & Safe): Ethereal Before Spells, Scepter Coil-First Priority, Hold Ethereal During Scepter Coil, Phase Shift Before Exit, Auto Exit, Emergency Exit HP%, Wind Waker/Eul Bridge, Waning Rift Back-Hop, and Hold Distance After Exit",
				"Added per-dive safe_used tracking (Full Safe executes 1 crisp rotation and exits cleanly even in Free Spells) and fixed cooldown reset when target leaves range after Jaunt/Blink",
				"Added 65-95u kiting hysteresis for completely smooth Hit -> Step Away rhythm with zero jitter",
			},
		},
		{
			ver = "v3.2.7",
			ru = {
				"Исправлен Кайтинг: убран преждевременный таймер отмены — отход теперь запускается СТРОГО после реального вылета снаряда в OnProjectile (ноль сбитых анимаций удара!)",
				"Полностью удалён старый прокаст и написан с нуля новый 2-режимный комбо-движок с авто-логикой спеллов и предметов (BKB, циклон, ченнелинг, сейв-баффы, эскейпы, кластеры, Scepter/Shard)",
				"Новый «Фулл сейф» на чистой 4-фазной логике (Вход -> Молниеносный бурст + отпрыг Rift -> Свежая Сейв-Орба -> Phase Shift -> 0-тик макс-рендж Jaunt) и новый быстрый «Фулл урон»",
			},
			en = {
				"Fixed Kiting: removed premature windup timer — step-away now triggers STRICTLY after real projectile launch in OnProjectile (zero cancelled attack animations!)",
				"Removed old combo completely and built a brand-new 2-mode Auto-Logic combo engine from scratch (auto-adapts to BKB, cyclone, channels, save buffs, escapes, clusters, Scepter/Shard)",
				"New 4-phase Full Safe engine (Instant Edge Blink -> Rapid Blitz + Back-Hop Rift -> Fresh Escape Orb -> Phase Shift -> 0-tick Max-Range Jaunt) and faster Full Damage engine",
			},
		},
		{
			ver = "v3.2.6",
			ru = {
				"Полностью переработан «Фулл сейф» прокаст: мгновенный Блинк без разворотов -> быстрый ситуативный прокаст и отпрыг Waning Rift -> свежая Сейв-Орба (полный полёт 2.6с) -> Phase Shift (Shard + Scepter Coil) -> 0-тик Ethereal Jaunt на макс дистанцию",
				"Ускорен и исправлен «Фулл урон» прокаст: вдвое быстрее цепочка предметов и спеллов, исправлен баг ситуативного ИИ, из-за которого пропускались Dream Coil и Hex по целям с 700–1100 HP",
				"Переделан Кайтинг: теперь настоящий Hit -> Отход -> Hit -> Отход на откате каждой тычки независимо от «Сохранять дистанцию %», с двойным детектом вылета тычки",
			},
			en = {
				"Rebuilt Full Safe combo from scratch: instant edge Blink (zero pre-dive spin) -> rapid situational burst & back-hop Waning Rift -> fresh Escape Orb (full 2.6s flight) -> Phase Shift (Shard + Scepter Coil) -> 0-tick max-range Ethereal Jaunt",
				"Fixed & accelerated Full Damage combo: 2x faster item/spell chaining and fixed situational AI bug that skipped Dream Coil/Hex on 700-1100 HP targets",
				"Rebuilt Kiting: true Hit -> Step Away -> Hit -> Step Away between every attack independent of Keep Distance %, with dual attack-launch detection",
			},
		},
		{
			ver = "v3.2.5",
			ru = {
				"Полностью переработан Хит-энд-ран и Кайтинг по эталону Invoker Pro: трекинг реального вылета тычки в OnProjectile (больше не сбивает замах!), мгновенная отмена бэксвинга и обход препятствий под ±45°",
				"Кайтинг теперь корректно работает и в режиме «К цели», и в режиме «К курсору», с нормальным шагом отхода и остановкой строго на кольце «Сохранять дистанцию %»",
				"Оба режима комбо (Blink и Waning Rift) теперь учитывают «Сохранять дистанцию %» и Хит-энд-ран: не прыгают в упор в мили-радиус, оставаясь на безопасном крае AoE и ренджа атаки",
			},
			en = {
				"Rebuilt Hit & Run and Kiting to Invoker Pro standard: tracks real attack projectile launch in OnProjectile (zero cancelled swings!), instant backswing cancel, and ±45° obstacle sidestepping",
				"Kiting now works cleanly in both To Target and To Cursor move styles with full kite stride and Keep Distance % ring spacing",
				"Both combo modes (Blink & Waning Rift) now honor Keep Distance % and Hit & Run instead of face-hugging melee range",
			},
		},
		{
			ver = "v3.2.4",
			ru = {
				"Исправлен режим комбо «Фулл сейф»: убран преждевременный уход в Phase Shift/Jaunt до выдачи прокаста и зависание после отхода, добавлен счётчик выданных кастов и работа без Blink",
				"Добавлен ситуативный ИИ-анализатор боя для обоих режимов: сам определяет ситуацию (BKB/эскейп, ченнелинг, сейв-баффы, высокий реген, уклонение, кластер врагов, добивание)",
				"Умный подбор предметов и скиллов под ситуацию: Hex/Abyssal против BKB и эскейпов, Nullifier против Ghost/Glimmer/Aeon/Windrun, Shiva/Vessel против регена, Bloodthorn против уклонения, экономия Dream Coil при простом добивании",
			},
			en = {
				"Fixed Full Safe combo mode: eliminated premature Phase Shift/Jaunt before landing burst and post-exit lock, added burst-cast tracking and smooth no-Blink safe poke",
				"Added live Situational Combat Analyzer for both modes (detects BKB/escapes, channels, save buffs, high regen, evasion, multi-hero clusters, and simple executes)",
				"Dynamic situational item & spell prioritization: Hex/Abyssal vs escapes/BKB, Nullifier vs Ghost/Glimmer/Aeon/Windrun, Shiva/Vessel vs regen, Bloodthorn vs evasion, saves Dream Coil on low-HP executes",
			},
		},
		{
			ver = "v3.2.3",
			ru = {
				"Улучшены оба про-режима комбо: мгновенная связка NO_TARGET-ампов в 0 тиков, тайминг приземления из циклона, более точный Jaunt и сейв-выпад без Blink",
				"Клавиша «Прокаст через Dream Coil»: после лучшего Blink + Dream Coil + Waning Rift автоматически продолжается выбранный режим комбо (Фулл урон / Фулл сейф)",
				"Полностью переработаны визуалы в мире: исправлено выключение, добавлен главный свитч, реальный центр разрыва Coil 600, иконки скиллов и клиппинг колец",
				"Индикатор лучшей точки Dream Coil теперь берёт мин. врагов напрямую из Авто-использования (дублирующий слайдер убран)",
			},
			en = {
				"Improved both pro combo modes: 0-tick NO_TARGET amp chaining, frame-0 cyclone landing casts, tighter Jaunt chase, and smoother no-Blink Full Safe poke",
				"Renamed to Dream Coil Combo Key: after optimal Blink + Dream Coil + Waning Rift, seamlessly continues into your selected Combo Mode (Full Damage / Full Safe)",
				"Overhauled World Visuals: fixed toggle-off behavior, added master visuals switch, true 600-unit Coil anchor radius, spell icon pills, and off-screen ring clipping",
				"Best Dream Coil indicator now reads Min Enemies directly from Auto Usage -> Auto Dream Coil (removed redundant slider)",
			},
		},
		{
			ver = "v3.2.2",
			ru = {
				"Мгновенное определение обновлений и changelog.txt на GitHub без 5-минутного кэша (через актуальный commit SHA ветки main)",
				"Автопроверка обновлений теперь запускается каждые 5 минут и стабильно работает и в главном меню, и в игре (OnUpdateEx + OnFrame)",
				"Исправлена работа кнопки «Проверить / Обновить» в режиме Авто (сразу запускает скачивание с индикатором прогресса)",
			},
			en = {
				"Instant GitHub update & changelog.txt detection bypassing 5-min Raw / 24-hr CDN cache via live main commit SHA",
				"Periodic auto-check interval shortened to 5 minutes and hooked into both OnUpdateEx and OnFrame for 100% reliability",
				"Improved manual Check / Update button in Auto mode (immediately downloads with live progress card)",
			},
		},
		{
			ver = "v3.2.1",
			ru = {
				"Полностью переработано комбо — теперь 2 чётких про-режима: «Фулл урон» и «Фулл сейф»",
				"Фулл урон: про-ротация на максимум ДПС (Blink/Orb-in -> Shiva/Veil -> Hex/Orchid -> Ethereal -> Coil -> Rift -> Orb в цель -> Dagon -> Shard Phase -> Refresher 2-й круг)",
				"Фулл сейф: неуловимый про-выпад (умная сейв-орба мимо врагов -> Blink -> быстрый контроль/прокаст + отскок Rift -> Phase Shift -> 0-тик Jaunt/Blink/Fallen Sky/Wind Waker + удержание сейфа)",
				"Исправлена загрузка обновлений с GitHub (приоритет ветки main) и живое чтение changelog.txt",
			},
			en = {
				"Completely reworked Combo into 2 dedicated pro modes: Full Damage and Full Safe",
				"Full Damage: pro max-DPS chain (Blink/Orb-in -> Shiva/Veil -> Hex/Orchid -> Ethereal -> Coil -> Rift -> Orb -> Dagon -> Shard Phase -> Refresher Round 2)",
				"Full Safe: pro untouchable hit & run (enemy-avoiding Escape Orb -> Blink -> instant burst + Safe Rift back-hop -> Phase Shift -> 0-tick Jaunt/Blink/Fallen Sky/Wind Waker + hold-safe lock)",
				"Fixed GitHub update downloads (main-first priority) and live changelog.txt fetching",
			},
		},
		{
			ver = "v3.2.0",
			ru = {
				"Добавлено встроенное автообновление через GitHub (ro33-it/puck-pro) с карточкой изменений и защитой от дубликатов",
				"Расширенный эскейп: Phase Shift -> Illusory Orb -> Ethereal Jaunt + 18 предметов эскейпа (включая Fallen Sky)",
				"Исправлены защитные предметы (Blade Mail, Pipe, Crimson, Bloodstone и др.) и их мгновенная активация сразу после Phase Shift",
				"Переработана вкладка Additional Settings в стиле Invoker Pro (выбор цели, Хит-энд-ран, контроль юнитов, индикаторы предметов)",
				"Убран Waning Rift из авто-сбития, добавлены Abyssal / Atos / Gleipnir; улучшена скорость и порядок прокаста",
			},
			en = {
				"Added built-in GitHub auto-updater (ro33-it/puck-pro) with in-game What's New card and duplicate guard",
				"Reworked Escape flow (Phase Shift -> Illusory Orb -> Ethereal Jaunt) + 18 configurable escape items including Fallen Sky",
				"Fixed defensive self-items (Blade Mail, Pipe, Crimson, Bloodstone, etc.) and zero-tick pop right after Phase Shift ends",
				"Redesigned Additional Settings to match Invoker Pro (Target Selection, Hit and Run, Unit Controller, Item Indicators)",
				"Removed Waning Rift from Auto Interrupt, added Abyssal / Atos / Gleipnir, and optimized burst item chaining",
			},
		},
		{
			ver = "v3.1.0",
			ru = {
				"3 режима комбо (Сейвовый Jaunt-прокаст, Полный урон, Неуловимый Teamfight) и приоритетный движок предметов",
				"Авто Phase Shift доджер (снаряды, скиллшоты, замахи 85+ опасных скиллов, бэкап через Eul/Wind Waker)",
				"Авто Dream Coil, авто-сбив TP/ченнелингов, авто-киллстил и кликабельные Вкл/Выкл кнопки на слотах инвентаря",
			},
			en = {
				"3 combo modes (Safe Jaunt Burst, All-In Burst, Elusive Teamfight) and drag-ordered item priority engine",
				"Auto Phase Shift dodger (projectiles, linear skillshots, 85+ dangerous AoE casts, Eul/Wind Waker backup)",
				"Auto Dream Coil, Auto Interrupt, Auto Killsteal, and clickable HUD inventory On/Off badges",
			},
		},
	},

	SPELLS = {
		orb = {
			ability = "puck_illusory_orb",
			menu = "Illusory Orb",
			target = "point",
			range = 1950,
			speed = 750,
			delay = 0.10,
			icon = "panorama/images/spellicons/puck_illusory_orb_png.vtex_c",
		},
		rift = {
			ability = "puck_waning_rift",
			menu = "Waning Rift",
			target = "point",
			range = 350,
			delay = 0.10,
			icon = "panorama/images/spellicons/puck_waning_rift_png.vtex_c",
		},
		phase = {
			ability = "puck_phase_shift",
			menu = "Phase Shift",
			target = "none",
			range = 0,
			delay = 0.01,
			icon = "panorama/images/spellicons/puck_phase_shift_png.vtex_c",
		},
		jaunt = {
			ability = "puck_ethereal_jaunt",
			menu = "Ethereal Jaunt",
			target = "none",
			range = 0,
			delay = 0.01,
			icon = "panorama/images/spellicons/puck_ethereal_jaunt_png.vtex_c",
		},
		coil = {
			ability = "puck_dream_coil",
			menu = "Dream Coil",
			target = "point",
			range = 750,
			delay = 0.10,
			icon = "panorama/images/spellicons/puck_dream_coil_png.vtex_c",
		},
	},

	ITEMS = {
		hex = { menu = "Hex", names = { "item_sheepstick" }, target = "enemy", range = 800, delay = 0.02, icon = "panorama/images/items/sheepstick_png.vtex_c" },
		abyssal = { menu = "Abyssal Blade", names = { "item_abyssal_blade" }, target = "enemy", range = 160, delay = 0.02, pierce = true, icon = "panorama/images/items/abyssal_blade_png.vtex_c" },
		bloodthorn = { menu = "Bloodthorn", names = { "item_bloodthorn" }, target = "enemy", range = 900, delay = 0.02, icon = "panorama/images/items/bloodthorn_png.vtex_c" },
		orchid = { menu = "Orchid", names = { "item_orchid" }, target = "enemy", range = 900, delay = 0.02, icon = "panorama/images/items/orchid_png.vtex_c" },
		nullifier = { menu = "Nullifier", names = { "item_nullifier" }, target = "enemy", range = 900, delay = 0.15, pierce = true, icon = "panorama/images/items/nullifier_png.vtex_c" },
		ethereal = { menu = "Ethereal Blade", names = { "item_ethereal_blade" }, target = "enemy", range = 800, delay = 0.18, icon = "panorama/images/items/ethereal_blade_png.vtex_c" },
		crellas_crozier = { menu = "Crella's Crozier", names = { "item_crellas_crozier", "item_crella_crozier", "item_crozier" }, match_pats = { "crella", "crozier" }, target = "none", range = 900, delay = 0.02, icon = "panorama/images/items/crellas_crozier_png.vtex_c" },
		dagon = { menu = "Dagon", names = { "item_dagon_5", "item_dagon_4", "item_dagon_3", "item_dagon_2", "item_dagon" }, target = "enemy", range = 640, delay = 0.02, icon = "panorama/images/items/dagon_5_png.vtex_c" },
		shiva = { menu = "Shiva's Guard", names = { "item_shivas_guard" }, target = "none", range = 840, delay = 0.05, icon = "panorama/images/items/shivas_guard_png.vtex_c" },
		veil = { menu = "Veil of Discord", names = { "item_veil_of_discord" }, target = "none", range = 900, delay = 0.02, icon = "panorama/images/items/veil_of_discord_png.vtex_c" },
		gleipnir = { menu = "Gleipnir", names = { "item_gungir" }, target = "point", range = 1100, aoe_edge = 240, delay = 0.20, icon = "panorama/images/items/gungir_png.vtex_c" },
		atos = { menu = "Rod of Atos", names = { "item_rod_of_atos" }, target = "enemy", range = 1100, delay = 0.20, icon = "panorama/images/items/rod_of_atos_png.vtex_c" },
		eul = { menu = "Eul's Scepter", names = { "item_cyclone" }, target = "enemy", range = 550, delay = 0.02, cyclone = 2.5, icon = "panorama/images/items/cyclone_png.vtex_c" },
		wind_waker = { menu = "Wind Waker", names = { "item_wind_waker" }, target = "enemy", range = 550, delay = 0.02, cyclone = 2.5, icon = "panorama/images/items/wind_waker_png.vtex_c" },
		vessel = { menu = "Spirit Vessel", names = { "item_spirit_vessel" }, target = "enemy", range = 750, delay = 0.02, icon = "panorama/images/items/spirit_vessel_png.vtex_c" },
		urn = { menu = "Urn of Shadows", names = { "item_urn_of_shadows" }, target = "enemy", range = 750, delay = 0.02, icon = "panorama/images/items/urn_of_shadows_png.vtex_c" },
		essence_distiller = { menu = "Essence Distiller", names = { "item_essence_distiller" }, target = "enemy", range = 850, delay = 0.02, icon = "panorama/images/items/essence_distiller_png.vtex_c" },
		bloodslinger = { menu = "Bloodslinger", names = { "item_bloodslinger" }, target = "point", range = 1200, aoe_edge = 220, delay = 0.20, speed = 1400, icon = "panorama/images/items/bloodslinger_png.vtex_c" },
		blood_grenade = { menu = "Blood Grenade", names = { "item_blood_grenade" }, target = "point", range = 900, aoe_edge = 240, delay = 0.10, speed = 1100, icon = "panorama/images/items/blood_grenade_png.vtex_c" },
		starforge = { menu = "Starforge", names = { "item_starforge" }, target = "point", range = 600, aoe_edge = 260, delay = 2.50, icon = "panorama/images/items/starforge_png.vtex_c" },
		meteor_hammer = { menu = "Meteor Hammer", names = { "item_meteor_hammer" }, target = "point", range = 600, aoe_edge = 260, delay = 2.50, icon = "panorama/images/items/meteor_hammer_png.vtex_c" },
		skypiercer = { menu = "Skypiercer", names = { "item_skypiercer" }, target = "enemy", range = 500, delay = 0.02, icon = "panorama/images/items/skypiercer_png.vtex_c" },
		caduceus = { menu = "Caduceus", names = { "item_caduceus", "item_staff_of_caduceus" }, match_pats = { "caduceus" }, target = "enemy", range = 550, delay = 0.02, icon = "panorama/images/items/caduceus_png.vtex_c" },
		diffusal = { menu = "Diffusal Blade", names = { "item_diffusal_blade" }, target = "enemy", range = 600, delay = 0.02, icon = "panorama/images/items/diffusal_blade_png.vtex_c" },
		disperser = { menu = "Disperser", names = { "item_disperser" }, target = "enemy", range = 600, delay = 0.02, icon = "panorama/images/items/disperser_png.vtex_c" },
		halberd = { menu = "Heaven's Halberd", names = { "item_heavens_halberd" }, target = "enemy", range = 500, delay = 0.02, icon = "panorama/images/items/heavens_halberd_png.vtex_c" },
		harpoon = { menu = "Harpoon", names = { "item_harpoon" }, target = "enemy", range = 700, delay = 0.20, icon = "panorama/images/items/harpoon_png.vtex_c" },
		force_staff = { menu = "Force Staff", names = { "item_force_staff" }, target = "enemy", range = 550, delay = 0.02, icon = "panorama/images/items/force_staff_png.vtex_c" },
		hurricane_pike = { menu = "Hurricane Pike", names = { "item_hurricane_pike" }, target = "enemy", range = 650, delay = 0.02, icon = "panorama/images/items/hurricane_pike_png.vtex_c" },
		refresher = { menu = "Refresher Orb", names = { "item_refresher", "item_refresher_shard" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/refresher_png.vtex_c" },
		bkb = { menu = "Black King Bar", names = { "item_black_king_bar" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/black_king_bar_png.vtex_c" },
		lotus = { menu = "Lotus Orb", names = { "item_lotus_orb" }, target = "self", range = 900, delay = 0.02, icon = "panorama/images/items/lotus_orb_png.vtex_c" },
		glimmer = { menu = "Glimmer Cape", names = { "item_glimmer_cape" }, target = "self", range = 600, delay = 0.02, icon = "panorama/images/items/glimmer_cape_png.vtex_c" },
		ghost = { menu = "Ghost Scepter", names = { "item_ghost" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/ghost_png.vtex_c" },
		bloodstone = { menu = "Bloodstone", names = { "item_bloodstone" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/bloodstone_png.vtex_c" },
		blade_mail = { menu = "Blade Mail", names = { "item_blade_mail" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/blade_mail_png.vtex_c" },
		manta = { menu = "Manta Style", names = { "item_manta" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/manta_png.vtex_c" },
		pipe = { menu = "Pipe of Insight", names = { "item_pipe" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/pipe_png.vtex_c" },
		crimson = { menu = "Crimson Guard", names = { "item_crimson_guard" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/crimson_guard_png.vtex_c" },
		solar = { menu = "Solar Crest", names = { "item_solar_crest" }, target = "self", range = 900, delay = 0.02, icon = "panorama/images/items/solar_crest_png.vtex_c" },
		mjollnir = { menu = "Mjollnir", names = { "item_mjollnir" }, target = "self", range = 900, delay = 0.02, icon = "panorama/images/items/mjollnir_png.vtex_c" },
		blink = { menu = "Blink Dagger", names = { "item_arcane_blink", "item_swift_blink", "item_overwhelming_blink", "item_blink" }, target = "point", range = 1200, delay = 0.02, icon = "panorama/images/items/blink_png.vtex_c" },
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
		silver_edge = { menu = "Silver Edge", names = { "item_silver_edge" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/silver_edge_png.vtex_c" },
		shadow_blade = { menu = "Shadow Blade", names = { "item_invis_sword" }, target = "none", range = 0, delay = 0.02, icon = "panorama/images/items/invis_sword_png.vtex_c" },
	},

	OFF_ORDER = {
		"hex", "abyssal", "bloodthorn", "orchid", "nullifier", "shiva", "veil",
		"ethereal", "dagon", "gleipnir", "atos", "eul", "wind_waker",
		"vessel", "urn", "essence_distiller", "bloodslinger", "starforge", "meteor_hammer",
		"skypiercer", "caduceus", "diffusal", "disperser", "halberd", "harpoon", "refresher", "blood_grenade",
	},
	DEF_ORDER = { "bkb", "lotus", "glimmer", "ghost", "bloodstone", "blade_mail", "manta", "pipe", "crimson", "solar", "mjollnir", "crellas_crozier" },
	NEUTRAL_OFF_ORDER = { "fallen_sky", "jidi_pollen_bag", "crippling_crossbow", "brick", "heavy_blade", "demonicon", "riftshadow_prism", "kobold_cup" },
	NEUTRAL_DEF_ORDER = { "minotaur_horn", "psychic_headband", "idol_of_screeauk", "ash_legion_shield", "metamorphic_mandible", "seeds_of_serenity", "polliwog_charm", "mana_draught", "flicker" },
	ESCAPE_ITEMS_ORDER = {
		"fallen_sky", "wind_waker", "eul", "force_staff", "hurricane_pike",
		"manta", "disperser", "lotus", "glimmer", "silver_edge", "shadow_blade",
		"ghost", "ethereal", "bkb", "minotaur_horn", "caduceus", "crellas_crozier",
	},
	LINK_ORDER = {
		"force_staff", "caduceus", "hurricane_pike", "atos", "eul", "wind_waker",
		"nullifier", "diffusal", "disperser", "halberd", "skypiercer",
		"orchid", "bloodthorn", "ethereal", "dagon", "hex",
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

	BANISH_MODS = {
		modifier_obsidian_destroyer_astral_imprisonment_prison = true,
		modifier_shadow_demon_disruption = true,
		modifier_tusk_snowball_movement = true,
		modifier_puck_phase_shift = true,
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

	DELAYED_DODGE_MODS = {
		modifier_lina_laguna_blade = true,
		modifier_lion_finger_of_death = true,
		modifier_necrolyte_reapers_scythe = true,
		modifier_kunkka_x_marks_the_spot = true,
		modifier_disruptor_glimpse = true,
		modifier_grimstroke_ink_creature_debuff = true,
		modifier_oracle_fortunes_end_channel_target = true,
		modifier_bex_eldritch_grasp_latch = true,
		modifier_bex_eldritch_grasp_pull = true,
		modifier_bex_eldritch_grasp_debuff = true,
		modifier_bex_howling_mass_tentacle = true,
		modifier_bex_cosmic_horrors_delay = true,
	},

	-- Modifier substring patterns for instant-latch / delayed-pull debuffs on Puck (checked in OnModifierCreate)
	MOD_DODGE_PATTERNS = {
		{ pat = "bex_eldritch_grasp", delay = 0.20, immediate = false },
		{ pat = "bex_grasp", delay = 0.20, immediate = false },
		{ pat = "bex_howling_mass_tentacle", delay = 0.16, immediate = false },
		{ pat = "bex_tentacle_pull", delay = 0.16, immediate = false },
		{ pat = "bex_tendril_pull", delay = 0.16, immediate = false },
	},

	-- Zero-cast-point AoE buffs on nearby enemies that latch/hit shortly after application
	ENEMY_AURA_CAST_MODS = {
		{ pat = "bex_eldritch_grasp", r = 610, delay = 0.24 },
	},

	-- Blacklist for dynamic unknown-spell classifier (prevents false-positive Phase Shifts)
	NON_DODGE_ENEMY_CASTS = {
		item_tpscroll = true,
		item_travel_boots = true,
		item_travel_boots_2 = true,
		tinker_keen_teleport = true,
		furion_teleportation = true,
		tinker_rearm = true,
		kotl_chakra_magic = true,
		keeper_of_the_light_chakra_magic = true,
		alchemist_chemical_rage = true,
		phantom_assassin_blur = true,
		invoker_quas = true,
		invoker_wex = true,
		invoker_exort = true,
		invoker_invoke = true,
		invoker_forge_spirit = true,
		invoker_ghost_walk = true,
		invoker_alacrity = true,
		clinkz_wind_walk = true,
		bounty_hunter_wind_walk = true,
		lycan_summon_wolves = true,
		lycan_shapeshift = true,
		lone_druid_spirit_bear = true,
		naga_siren_mirror_image = true,
		terrorblade_conjure_image = true,
		terrorblade_metamorphosis = true,
		chaos_knight_phantasm = true,
		sven_gods_strength = true,
		sven_warcry = true,
		troll_warlord_battle_trance = true,
		ursa_overpower = true,
		ursa_enrage = true,
		juggernaut_healing_ward = true,
		enigma_demonic_conversion = true,
		furion_force_of_nature = true,
		shadow_shaman_mass_serpent_ward = true,
		undying_tombstone = true,
		warlock_shadow_word = true,
		dazzle_shallow_grave = true,
		omniknight_guardian_angel = true,
		omniknight_martyr = true,
		oracle_false_promise = true,
		wisp_tether = true,
		wisp_relocate = true,
		chen_hand_of_god = true,
		treant_living_armor = true,
		antimage_blink = true,
		queenofpain_blink = true,
		faceless_void_time_walk = true,
		puck_phase_shift = true,
		puck_ethereal_jaunt = true,
		dark_willow_shadow_realm = true,
		slark_shadow_dance = true,
		weaver_shukuchi = true,
		weaver_time_lapse = true,
		mirana_invis = true,
		monkey_king_tree_dance = true,
		meepo_poof = true,
		bex_shriek_stop = true,
		bex_madness = true,
		largo_amphibian_rhapsody = true,
		largo_song_double_time = true,
		largo_song_good_vibrations = true,
		largo_croak_of_genius = true,
		kez_switch_weapons = true,
		kez_falcon_rush = true,
		ringmaster_the_box = true,
		ringmaster_spotlight = true,
		ringmaster_escape_act = true,
		ringmaster_impalement = true,
		ringmaster_wheel = true,
		windrunner_powershot = true,
		storm_spirit_ball_lightning = true,
		storm_spirit_static_remnant = true,
		sniper_assassinate = true,
		sniper_shrapnel = true,
		sniper_take_aim = true,
		phantom_assassin_stifling_dagger = true,
		mirana_arrow = true,
	},

	DOT_BLINK_MODS = {
		modifier_item_urn_damage = true,
		modifier_item_spirit_vessel_damage = true,
		modifier_item_radiance_burn = true,
		modifier_pudge_rot = true,
		modifier_jakiro_macropyre_burn = true,
		modifier_jakiro_dual_breath_burn = true,
		modifier_jakiro_liquid_fire_burn = true,
		modifier_venomancer_venomous_gale = true,
		modifier_venomancer_poison_sting = true,
		modifier_alchemist_acid_spray = true,
		modifier_doom_bringer_doom = true,
		modifier_viper_corrosive_skin_slow = true,
		modifier_viper_viper_strike_slow = true,
		modifier_viper_poison_attack_slow = true,
		modifier_huskar_burning_spear_debuff = true,
		modifier_queenofpain_shadow_strike = true,
		modifier_batrider_firefly = true,
		modifier_sandking_sand_storm = true,
		modifier_leshrac_pulse_nova = true,
		modifier_dark_seer_ion_shell = true,
	},

	TP_CHANNEL_ABILITIES = {
		item_tpscroll = true,
		item_travel_boots = true,
		item_travel_boots_2 = true,
		tinker_keen_teleport = true,
		furion_teleportation = true,
	},

	-- Expanded 85+ high-impact AoE, skillshot, and targeted spells with facing flag (dir = true -> check angle toward Puck)
	DANGEROUS_AOE_CASTS = {
		magnataur_reverse_polarity = { r = 470, dir = false },
		magnataur_shockwave = { r = 1250, dir = true },
		magnataur_skewer = { r = 1000, dir = true },
		tidehunter_ravage = { r = 1280, dir = false },
		tidehunter_gush = { r = 900, dir = true },
		axe_berserkers_call = { r = 400, dir = false },
		axe_culling_blade = { r = 340, dir = true },
		centaur_hoof_stomp = { r = 410, dir = false, delay = 0.48, aoe_r = 370 },
		centaur_double_edge = { r = 430, dir = false, hold_dur = 0.28 },
		slardar_slithereen_crush = { r = 420, dir = false },
		earthshaker_enchant_totem = { r = 400, dir = false },
		earthshaker_fissure = { r = 1450, dir = true },
		enigma_black_hole = { r = 750, dir = false },
		faceless_void_chronosphere = { r = 880, dir = false },
		obsidian_destroyer_sanity_eclipse = { r = 950, dir = false },
		obsidian_destroyer_astral_imprisonment = { r = 780, dir = true },
		puck_dream_coil = { r = 850, dir = false },
		puck_waning_rift = { r = 520, dir = false },
		puck_illusory_orb = { r = 1400, dir = true },
		sandking_burrowstrike = { r = 1220, dir = true, min_cos = 0.65, hold_dur = 0.36 },
		lion_impale = { r = 980, dir = true },
		lion_finger_of_death = { r = 980, dir = true },
		lina_laguna_blade = { r = 980, dir = true },
		lina_light_strike_array = { r = 820, dir = true, min_cos = 0.45, delay = 0.46, aoe_r = 290 },
		lina_dragon_slave = { r = 1150, dir = true },
		leshrac_split_earth = { r = 820, dir = true, min_cos = 0.45, delay = 0.32, aoe_r = 280 },
		queenofpain_sonic_wave = { r = 1150, dir = true },
		queenofpain_scream_of_pain = { r = 580, dir = false },
		monkey_king_boundless_strike = { r = 1200, dir = true },
		nevermore_requiem = { r = 1000, dir = false },
		nevermore_shadowraze1 = { r = 480, dir = true },
		nevermore_shadowraze2 = { r = 740, dir = true },
		nevermore_shadowraze3 = { r = 980, dir = true },
		mars_spear = { r = 1250, dir = true },
		mars_arena_of_blood = { r = 860, dir = false },
		mars_gods_rebuke = { r = 560, dir = true },
		pudge_meat_hook = { r = 1400, dir = true },
		pudge_dismember = { r = 320, dir = true },
		jakiro_ice_path = { r = 1250, dir = true },
		jakiro_dual_breath = { r = 950, dir = true },
		jakiro_macropyre = { r = 1450, dir = true },
		tiny_avalanche = { r = 780, dir = true },
		tiny_toss = { r = 400, dir = false },
		kunkka_torrent = { r = 1050, dir = true, min_cos = 0.45, delay = 1.50, aoe_r = 260 },
		kunkka_ghostship = { r = 1150, dir = true },
		legion_commander_duel = { r = 380, dir = true },
		bane_fiends_grip = { r = 750, dir = true },
		bane_brain_sap = { r = 750, dir = true },
		bane_nightmare = { r = 750, dir = true },
		shadow_shaman_shackles = { r = 560, dir = true },
		shadow_shaman_ether_shock = { r = 720, dir = true },
		doom_bringer_doom = { r = 680, dir = true },
		primal_beast_pulverize = { r = 380, dir = true },
		primal_beast_onslaught = { r = 1200, dir = true },
		sven_storm_bolt = { r = 760, dir = true },
		zuus_lightning_bolt = { r = 950, dir = true },
		zuus_thundergods_wrath = { r = 99999, dir = false },
		zuus_arc_lightning = { r = 920, dir = true },
		crystal_maiden_crystal_nova = { r = 1050, dir = true },
		crystal_maiden_frostbite = { r = 720, dir = true },
		nyx_assassin_impale = { r = 880, dir = true },
		windrunner_shackleshot = { r = 920, dir = true },
		invoker_tornado = { r = 1500, dir = true },
		invoker_deafening_blast = { r = 1150, dir = true },
		invoker_chaos_meteor = { r = 1050, dir = true },
		skywrath_mage_mystic_flare = { r = 1250, dir = true },
		skywrath_mage_concussive_shot = { r = 1400, dir = false },
		shadow_demon_disruption = { r = 750, dir = true },
		tusk_walrus_punch = { r = 320, dir = true },
		tusk_ice_shards = { r = 1400, dir = true },
		void_spirit_aether_remnant = { r = 950, dir = true },
		void_spirit_astral_step = { r = 1150, dir = true },
		snapfire_scatterblast = { r = 880, dir = true },
		hoodwink_bushwhack = { r = 1150, dir = true },
		muerta_dead_shot = { r = 1100, dir = true },
		marci_dispose = { r = 350, dir = true },
		lich_frost_nova = { r = 750, dir = true },
		lich_chain_frost = { r = 850, dir = true },
		vengefulspirit_magic_missile = { r = 780, dir = true },
		skeleton_king_hellfire_blast = { r = 700, dir = true },
		chaos_knight_chaos_bolt = { r = 720, dir = true },
		ogre_magi_fireblast = { r = 640, dir = true },
		rubick_fade_bolt = { r = 920, dir = true },
		beastmaster_primal_roar = { r = 740, dir = true },
		juggernaut_omni_slash = { r = 500, dir = true },
		huskar_life_break = { r = 680, dir = true },
		spirit_breaker_nether_strike = { r = 850, dir = true },
		drow_ranger_wave_of_silence = { r = 980, dir = true },
		death_prophet_carrion_swarm = { r = 1050, dir = true },
		death_prophet_silence = { r = 1050, dir = true },
		bloodseeker_rupture = { r = 900, dir = true },
		razor_plasma_field = { r = 750, dir = false },
		viper_viper_strike = { r = 700, dir = true },
		venomancer_venomous_gale = { r = 950, dir = true },
		batrider_flaming_lasso = { r = 320, dir = true },
		brewmaster_thunder_clap = { r = 460, dir = false },
		elder_titan_echo_stomp = { r = 540, dir = false },
		storm_spirit_electric_vortex = { r = 420, dir = true },
		ember_spirit_searing_chains = { r = 450, dir = false },
		disruptor_glimpse = { r = 1450, dir = true },
		grimstroke_dark_artistry = { r = 1450, dir = true },
		grimstroke_soul_chain = { r = 950, dir = true },
		techies_suicide = { r = 1100, dir = true },
		techies_blast_off = { r = 1100, dir = true },
		necrolyte_reapers_scythe = { r = 750, dir = true },
		necrolyte_death_pulse = { r = 580, dir = false },
		-- Bex (npc_dota_hero_bex, HeroID 150)
		bex_cosmic_horrors = { r = 1120, dir = true, min_cos = 0.45, delay = 0.72, aoe_r = 320 },
		bex_shriek = { r = 1180, dir = true, min_cos = 0.42, hold_dur = 0.55 },
		bex_howling_mass = { r = 420, dir = false },
		bex_engorge = { r = 470, dir = false, hold_dur = 0.38 },
		bex_tendril = { r = 960, dir = true, min_cos = 0.45 },
		bex_tendril_strike = { r = 860, dir = true, min_cos = 0.45 },
		-- Largo (npc_dota_hero_largo, HeroID 155)
		largo_catchy_lick = { r = 780, dir = true, min_cos = 0.55 },
		largo_frogstomp = { r = 1050, dir = true, min_cos = 0.45, delay = 0.48, aoe_r = 380 },
		largo_song_fight_song = { r = 820, dir = false },
		-- Kez (npc_dota_hero_kez, HeroID 145)
		kez_echo_slash = { r = 760, dir = true, min_cos = 0.45 },
		kez_grappling_claw = { r = 920, dir = true, min_cos = 0.55 },
		kez_talon_toss = { r = 1250, dir = true, min_cos = 0.55 },
		kez_raptor_dance = { r = 520, dir = false, hold_dur = 0.45 },
		kez_ravens_veil = { r = 560, dir = false },
		kez_shodo_sai = { r = 520, dir = true, min_cos = 0.45 },
		-- Ringmaster (npc_dota_hero_ringmaster, HeroID 131)
		ringmaster_tame_the_beasts = { r = 950, dir = true, min_cos = 0.45 },
		-- Dawnbreaker & key summons / neutrals
		dawnbreaker_fire_wreath = { r = 520, dir = true, min_cos = 0.45 },
		dawnbreaker_celestial_hammer = { r = 1350, dir = true, min_cos = 0.55 },
		dawnbreaker_solar_guardian = { r = 600, dir = false },
		centaur_khan_war_stomp = { r = 340, dir = false },
		polar_furbolg_ursa_warrior_thunder_clap = { r = 360, dir = false },
		visage_summon_familiars_stone_form = { r = 400, dir = false },
	},

	-- Linear projectile width/radius overrides for wide waves and cones
	LINEAR_PROJ_RADIUS = {
		{ pat = "shriek", r = 270 },
		{ pat = "bex", r = 230 },
		{ pat = "sonic_wave", r = 330 },
		{ pat = "deafening_blast", r = 260 },
		{ pat = "shockwave", r = 220 },
		{ pat = "dragon_slave", r = 220 },
		{ pat = "carrion_swarm", r = 260 },
		{ pat = "crypt_swarm", r = 260 },
		{ pat = "wave_of_silence", r = 260 },
		{ pat = "silence_wave", r = 260 },
		{ pat = "multishot", r = 115 },
		{ pat = "tornado", r = 215 },
		{ pat = "ghostship", r = 380 },
		{ pat = "macropyre", r = 240 },
		{ pat = "dual_breath", r = 210 },
		{ pat = "ice_path", r = 165 },
		{ pat = "fissure", r = 210 },
		{ pat = "impale", r = 155 },
		{ pat = "burrowstrike", r = 175 },
		{ pat = "aether_remnant", r = 145 },
		{ pat = "meat_hook", r = 140 },
		{ pat = "pudge_meathook", r = 140 },
		{ pat = "arrow", r = 140 },
		{ pat = "spear", r = 140 },
		{ pat = "powershot", r = 145 },
		{ pat = "impalement", r = 135 },
		{ pat = "dark_artistry", r = 165 },
		{ pat = "venomous_gale", r = 160 },
	},

	-- Delayed ground-AoE warning particles that trigger Auto Phase Shift right before impact
	PARTICLE_DODGE_PATTERNS = {
		{ pat = "bex_cosmic_horror", r = 320, delay = 0.72, name = "bex_cosmic_horrors", skip_entity_pos = true },
		{ pat = "bex_horrors", r = 320, delay = 0.72, name = "bex_cosmic_horrors", skip_entity_pos = true },
		{ pat = "bex_shriek_radial", r = 560, delay = 0.25, name = "bex_shriek_radial" },
		{ pat = "bex_tendril_strike", r = 210, delay = 0.30, name = "bex_tendril_strike" },
		{ pat = "bex_engorge", r = 420, delay = 0.24, name = "bex_engorge" },
		{ pat = "largo_frogstomp", r = 380, delay = 0.48, name = "largo_frogstomp" },
		{ pat = "invoker_sun_strike_team", r = 210, delay = 1.65, name = "invoker_sun_strike" },
		{ pat = "kunkka_spell_torrent_bubbles", r = 260, delay = 1.55, name = "kunkka_torrent" },
		{ pat = "lina_spell_light_strike_array_ray_team", r = 290, delay = 0.48, name = "lina_light_strike_array" },
		{ pat = "leshrac_split_earth", r = 280, delay = 0.32, name = "leshrac_split_earth" },
	},

	-- Linear skillshots that prefer lateral sidestepping before spending Phase Shift
	SIDESTEP_LINEAR_PATTERNS = {
		"powershot",
		"impalement",
		"pudge_meathook",
		"meat_hook",
		"mars_spear",
		"ice_path",
		"macropyre",
		"fissure",
		"dragon_slave",
		"venomous_gale",
		"dark_artistry",
		"ghostship",
		"shockwave",
		"tornado",
	},

	-- Channels that should NOT automatically burn Dream Coil in Auto Interrupt or Combo Coil-First
	NO_COIL_INTERRUPT_CHANNELS = {
		ringmaster_tame_the_beasts = true,
		windrunner_powershot = true,
		keeper_of_the_light_illuminate = true,
		primal_beast_onslaught = true,
		oracle_fortunes_end = true,
		elder_titan_echo_stomp = true,
	},

	COIL_THREAT_SPELLS = {
		lion_voodoo = { kind = "instant", r = 600, w = 240 },
		shadow_shaman_voodoo = { kind = "instant", r = 550, w = 240 },
		rubick_telekinesis = { kind = "instant", r = 650, w = 240 },
		axe_berserkers_call = { kind = "instant", r = 360, w = 260 },
		legion_commander_duel = { kind = "instant", r = 320, w = 260 },
		skywrath_mage_ancient_seal = { kind = "instant", r = 750, w = 220 },
		night_stalker_crippling_fear = { kind = "instant", r = 420, w = 240 },
		riki_smoke_screen = { kind = "instant", r = 620, w = 240 },
		item_sheepstick = { kind = "instant", r = 820, w = 260 },
		item_orchid = { kind = "instant", r = 900, w = 220 },
		item_bloodthorn = { kind = "instant", r = 900, w = 220 },
		life_stealer_rage = { kind = "bkb", r = 480, w = 180 },
		juggernaut_blade_fury = { kind = "bkb", r = 460, w = 180 },
		abaddon_borrowed_time = { kind = "bkb", r = 420, w = 160 },
		item_black_king_bar = { kind = "bkb", r = 520, w = 200 },
		disruptor_static_storm = { kind = "counter", r = 900, w = 240 },
		disruptor_kinetic_field = { kind = "counter", r = 900, w = 180 },
		disruptor_glimpse = { kind = "counter", r = 1400, w = 180 },
		jakiro_ice_path = { kind = "counter", r = 1100, w = 190 },
		faceless_void_chronosphere = { kind = "counter", r = 880, w = 280 },
		enigma_black_hole = { kind = "counter", r = 700, w = 280 },
		nevermore_requiem = { kind = "counter", r = 650, w = 220 },
		magnataur_skewer = { kind = "forced", r = 650, w = 230 },
		magnataur_reverse_polarity = { kind = "forced", r = 460, w = 270 },
		vengefulspirit_nether_swap = { kind = "forced", r = 1000, w = 230 },
		pudge_meat_hook = { kind = "forced", r = 1200, w = 210 },
		pudge_dismember = { kind = "forced", r = 340, w = 250 },
	},

	-- High-punish setup stuns/disables that punish stationary self-Eul landing
	SETUP_STUNS = {
		axe_berserkers_call = true,
		faceless_void_chronosphere = true,
		magnataur_reverse_polarity = true,
		enigma_black_hole = true,
		lina_light_strike_array = true,
		leshrac_split_earth = true,
		kunkka_torrent = true,
		jakiro_ice_path = true,
		pudge_meat_hook = true,
		mirana_arrow = true,
		invoker_sun_strike = true,
		invoker_chaos_meteor = true,
		lion_impale = true,
		lion_voodoo = true,
		shadow_shaman_voodoo = true,
		legion_commander_duel = true,
		batrider_flaming_lasso = true,
		doom_bringer_doom = true,
		centaur_hoof_stomp = true,
		slardar_slithereen_crush = true,
		sandking_burrowstrike = true,
		void_spirit_aether_remnant = true,
		item_sheepstick = true,
	},

	-- Instant NO_TARGET items that do not interrupt facing or need pending_cast stall
	INSTANT_SELF_ITEMS = {
		shiva = true,
		veil = true,
		crellas_crozier = true,
		bkb = true,
		ghost = true,
		bloodstone = true,
		blade_mail = true,
		manta = true,
		pipe = true,
		crimson = true,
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
		silver_edge = true,
		shadow_blade = true,
	},

	DAGON_DAMAGE = { 400, 500, 600, 700, 800 },
	FOUNTAIN_RADIANT = Vector(-7150, -6650, 384),
	FOUNTAIN_DIRE = Vector(7000, 6500, 384),

	IMMUNE_STATE_MAP = {
		[Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE] = true,
		[Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE] = true,
	},

	-- Projectile Linken's breakers (speed in u/s); instant breakers are omitted (nil)
	LINKEN_PROJ_SPEED = {
		atos = 1500,
		nullifier = 1100,
		ethereal = 1100,
		skypiercer = 1400,
		harpoon = 1400,
	},

	-- Situational Combat AI lookup tables
	ESCAPE_SPELLS = {
		antimage_blink = true,
		queenofpain_blink = true,
		faceless_void_time_walk = true,
		juggernaut_blade_fury = true,
		life_stealer_rage = true,
		ember_spirit_activate_fire_remnant = true,
		ember_spirit_sleight_of_fist = true,
		storm_spirit_ball_lightning = true,
		morphling_waveform = true,
		slark_dark_pact = true,
		slark_shadow_dance = true,
		puck_phase_shift = true,
		puck_ethereal_jaunt = true,
		weaver_time_lapse = true,
		weaver_shukuchi = true,
		void_spirit_astral_step = true,
		void_spirit_dissimilate = true,
		phoenix_supernova = true,
		phoenix_icarus_dive = true,
		riki_tricks_of_the_trade = true,
		pangolier_swashbuckle = true,
		sandking_burrowstrike = true,
		oracle_false_promise = true,
		abaddon_borrowed_time = true,
		dazzle_shallow_grave = true,
		dark_willow_shadow_realm = true,
		mirana_leap = true,
		phantom_assassin_phantom_strike = true,
		magnataur_skewer = true,
		spirit_breaker_charge_of_darkness = true,
		timber_saw_timber_chain = true,
		shredder_timber_chain = true,
	},
	SAVE_BUFF_MODS = {
		modifier_ghost_state = true,
		modifier_item_ethereal_blade_ethereal = true,
		modifier_item_glimmer_cape_fade = true,
		modifier_item_aeon_disk_buff = true,
		modifier_necrolyte_sadist_active = true,
		modifier_pugna_decrepify = true,
		modifier_windrunner_windrun = true,
		modifier_windrunner_windrun_invis = true,
		modifier_omniknight_martyr = true,
		modifier_omniknight_guardian_angel = true,
		modifier_ursa_overpower = true,
		modifier_monkey_king_quadruple_tap_bonuses = true,
		modifier_dark_seer_surge = true,
		modifier_item_crimson_guard_extra = true,
		modifier_item_solar_crest_armor_addition = true,
		modifier_item_pavise_shield = true,
		modifier_item_satanic_unholy = true,
	},
	EVASION_MODS = {
		modifier_phantom_assassin_blur_active = true,
		modifier_windrunner_windrun = true,
		modifier_arc_warden_magnetic_field_evasion = true,
		modifier_brewmaster_drunken_brawler_passive = true,
	},
	REGEN_HEROES = {
		npc_dota_hero_huskar = true,
		npc_dota_hero_morphling = true,
		npc_dota_hero_alchemist = true,
		npc_dota_hero_necrolyte = true,
		npc_dota_hero_shredder = true,
		npc_dota_hero_bristleback = true,
		npc_dota_hero_life_stealer = true,
		npc_dota_hero_death_prophet = true,
		npc_dota_hero_leshrac = true,
		npc_dota_hero_pudge = true,
		npc_dota_hero_dragon_knight = true,
		npc_dota_hero_bloodseeker = true,
		npc_dota_hero_wisp = true,
		npc_dota_hero_abaddon = true,
		npc_dota_hero_oracle = true,
	},
	CARRY_HEROES = {
		npc_dota_hero_phantom_assassin = true,
		npc_dota_hero_sven = true,
		npc_dota_hero_ursa = true,
		npc_dota_hero_troll_warlord = true,
		npc_dota_hero_faceless_void = true,
		npc_dota_hero_juggernaut = true,
		npc_dota_hero_slark = true,
		npc_dota_hero_terrorblade = true,
		npc_dota_hero_luna = true,
		npc_dota_hero_medusa = true,
		npc_dota_hero_drow_ranger = true,
		npc_dota_hero_sniper = true,
		npc_dota_hero_morphling = true,
		npc_dota_hero_templar_assassin = true,
		npc_dota_hero_monkey_king = true,
		npc_dota_hero_clinkz = true,
		npc_dota_hero_muerta = true,
		npc_dota_hero_life_stealer = true,
		npc_dota_hero_windrunner = true,
		npc_dota_hero_weaver = true,
	},

	-- Ground AoE hazard modifiers (scanned on thinkers & enemies for Threat-Aware Positioning)
	GROUND_HAZARD_MODS = {
		modifier_jakiro_macropyre_thinker = { r = 340 },
		modifier_alchemist_acid_spray_thinker = { r = 560 },
		modifier_disruptor_static_storm = { r = 500 },
		modifier_mars_arena_of_blood_thinker = { r = 560 },
		modifier_enigma_black_hole_thinker = { r = 460 },
		modifier_enigma_midnight_pulse_thinker = { r = 560 },
		modifier_faceless_void_chronosphere_freeze = { r = 480 },
		modifier_underlord_pit_of_malice_thinker = { r = 430 },
		modifier_skywrath_mage_mystic_flare_thinker = { r = 240 },
		modifier_sandking_sand_storm = { r = 520 },
		modifier_leshrac_pulse_nova = { r = 480 },
		modifier_pudge_rot = { r = 300 },
		modifier_dark_willow_bramble_maze_thinker = { r = 480 },
		modifier_viper_nethertoxin_thinker = { r = 400 },
		modifier_riki_smoke_screen_thinker = { r = 400 },
		modifier_crystal_maiden_freezing_field = { r = 700 },
		modifier_sniper_shrapnel_thinker = { r = 450 },
		modifier_warlock_upheaval = { r = 520 },
		modifier_bex_howling_mass = { r = 320 },
		modifier_bex_shriek = { r = 550 },
		modifier_ringmaster_wheel_mesmerize_pull = { r = 560 },
		modifier_ringmaster_wheel_thinker = { r = 560 },
	},

	-- Particle name patterns for ground AoE hazards (populated via OnParticleCreate)
	PARTICLE_HAZARDS = {
		{ pat = "macropyre", r = 360, dur = 6.5 },
		{ pat = "acid_spray", r = 560, dur = 8.0 },
		{ pat = "static_storm", r = 500, dur = 5.5 },
		{ pat = "arena_of_blood", r = 560, dur = 6.5 },
		{ pat = "black_hole", r = 460, dur = 4.2 },
		{ pat = "chronosphere", r = 480, dur = 5.2 },
		{ pat = "pit_of_malice", r = 430, dur = 6.5 },
		{ pat = "mystic_flare", r = 240, dur = 2.6 },
		{ pat = "nethertoxin", r = 400, dur = 6.5 },
		{ pat = "midnight_pulse", r = 560, dur = 7.0 },
		{ pat = "smoke_screen", r = 400, dur = 5.5 },
		{ pat = "bex_cosmic_horror", r = 320, dur = 2.0 },
		{ pat = "bex_shriek", r = 550, dur = 4.0 },
		{ pat = "bex_howling_mass", r = 320, dur = 4.0 },
		{ pat = "ringmaster_wheel", r = 560, dur = 4.4 },
	},

	-- Adaptive Threat Spacing: melee disablers/carries to keep distance from (>= r) when their threat is ready
	MELEE_THREAT_HEROES = {
		npc_dota_hero_axe = { ab = "axe_berserkers_call", r = 470 },
		npc_dota_hero_magnataur = { ab = "magnataur_reverse_polarity", r = 510 },
		npc_dota_hero_slardar = { ab = "slardar_slithereen_crush", r = 460 },
		npc_dota_hero_centaur = { ab = "centaur_hoof_stomp", r = 460 },
		npc_dota_hero_tidehunter = { ab = "tidehunter_ravage", r = 510 },
		npc_dota_hero_legion_commander = { ab = "legion_commander_duel", r = 460 },
		npc_dota_hero_enigma = { ab = "enigma_black_hole", r = 540 },
		npc_dota_hero_faceless_void = { ab = "faceless_void_chronosphere", r = 540 },
		npc_dota_hero_pudge = { ab = "pudge_dismember", r = 430 },
		npc_dota_hero_batrider = { ab = "batrider_flaming_lasso", r = 430 },
		npc_dota_hero_earthshaker = { ab = "earthshaker_enchant_totem", r = 450 },
		npc_dota_hero_primal_beast = { ab = "primal_beast_pulverize", r = 450 },
		npc_dota_hero_ursa = { ab = nil, r = 430 },
		npc_dota_hero_troll_warlord = { ab = nil, r = 430 },
		npc_dota_hero_sven = { ab = nil, r = 440 },
	},

	-- Adaptive Threat Spacing: ranged heroes to close distance against (e.g. Drow Marksmanship disabled <400u!)
	CLOSE_IN_HEROES = {
		npc_dota_hero_drow_ranger = 325,
		npc_dota_hero_sniper = 385,
	},

	-- Off-Target Split Control priority savers & counter-initiators
	SAVER_HEROES = {
		npc_dota_hero_dazzle = true,
		npc_dota_hero_oracle = true,
		npc_dota_hero_shadow_demon = true,
		npc_dota_hero_abaddon = true,
		npc_dota_hero_omniknight = true,
		npc_dota_hero_winter_wyvern = true,
		npc_dota_hero_pugna = true,
		npc_dota_hero_tusk = true,
		npc_dota_hero_wisp = true,
		npc_dota_hero_ringmaster = true,
		npc_dota_hero_chen = true,
		npc_dota_hero_undying = true,
		npc_dota_hero_enigma = true,
		npc_dota_hero_magnataur = true,
		npc_dota_hero_faceless_void = true,
		npc_dota_hero_axe = true,
		npc_dota_hero_tidehunter = true,
		npc_dota_hero_earthshaker = true,
		npc_dota_hero_bane = true,
		npc_dota_hero_rubick = true,
		npc_dota_hero_lion = true,
		npc_dota_hero_shadow_shaman = true,
		npc_dota_hero_silencer = true,
	},

	-- Primary priority items eligible before Rift/Coil in exact ui.items:ListEnabled() drag order
	PRE_SPELL_ITEMS = {
		hex = true,
		abyssal = true,
		bloodthorn = true,
		orchid = true,
		nullifier = true,
		ethereal = true,
		dagon = true,
		shiva = true,
		veil = true,
		gleipnir = true,
		atos = true,
	},
}

-- Build fast lookup maps (exact invoker_pro.lua pattern)
K.ITEM_BY_MENU = {}
for id, def in pairs(K.ITEMS) do
	K.ITEM_BY_MENU[def.menu] = id
end

K.HUD_ITEM_MAP = {}
for _, id in ipairs(K.OFF_ORDER) do
	for _, nm in ipairs(K.ITEMS[id].names) do
		K.HUD_ITEM_MAP[nm] = { id = id, def = K.ITEMS[id], kind = "off" }
	end
end
for _, id in ipairs(K.DEF_ORDER) do
	for _, nm in ipairs(K.ITEMS[id].names) do
		K.HUD_ITEM_MAP[nm] = { id = id, def = K.ITEMS[id], kind = "def" }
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
-- Menu Setup (Heroes -> Hero List -> Puck Pro, identical style to Invoker Pro)
-- ============================================================================
local ui = {}

do
	local tab = UI.Create("Heroes", "Hero List", "Puck Pro")
	tab:Image(K.HERO_ICON)

	-- 1. Main Settings
	local p_main = tab:Create("Main Settings")
	local g_combo = p_main:Create("pkp_group_combo", Enum.GroupSide.Left)
	local g_items = p_main:Create("pkp_group_items", Enum.GroupSide.Right)
	local g_escape = p_main:Create("pkp_group_escape", Enum.GroupSide.Right)

	ui.enable = g_combo:Switch("pkp_enable", true, "\u{f011}")
	ui.enable:ToolTip("pkp_enable_tip")
	local g_core = ui.enable:Gear("pkp_gear_core")
	ui.debug = g_core:Switch("pkp_debug", false, "\u{f188}")
	ui.debug:ToolTip("pkp_debug_tip")
	ui.manual_pause = g_core:Slider("pkp_manual_pause", 0.0, 5.0, 0.8, "%.1f s")
	ui.manual_pause:Icon("\u{f017}")
	ui.manual_pause:ToolTip("pkp_manual_pause_tip")
	ui.fog_combo_time = g_core:Slider("pkp_fog_combo_time", 0.0, 2.5, 1.2, "%.1f s")
	ui.fog_combo_time:Icon("\u{f06e}")
	ui.fog_combo_time:ToolTip("pkp_fog_combo_time_tip")
	ui.keep_phase = g_core:Switch("pkp_keep_phase", true, K.SPELLS.phase.icon)
	ui.keep_phase:ToolTip("pkp_keep_phase_tip")

	ui.combo_key = g_combo:Bind("pkp_combo_key", Enum.ButtonCode.KEY_MOUSE5, "\u{f11c}")
	ui.combo_key:ToolTip("pkp_combo_key_tip")
	ui.combo_key:Properties(L("pkp_bind_combo"))
	local g_elusive = ui.combo_key:Gear("pkp_gear_elusive")
	ui.full_dmg_eblade_first = g_elusive:Switch("pkp_full_dmg_eblade_first", true, K.ITEMS.ethereal.icon)
	ui.full_dmg_eblade_first:ToolTip("pkp_full_dmg_eblade_first_tip")
	ui.scepter_coil_first = g_elusive:Switch("pkp_scepter_coil_first", true, K.SPELLS.coil.icon)
	ui.scepter_coil_first:ToolTip("pkp_scepter_coil_first_tip")
	ui.scepter_block_eblade = g_elusive:Switch("pkp_scepter_block_eblade", false, K.ITEMS.ethereal.icon)
	ui.scepter_block_eblade:ToolTip("pkp_scepter_block_eblade_tip")
	ui.safe_rift_hop = g_elusive:Switch("pkp_safe_rift_hop", true, K.SPELLS.rift.icon)
	ui.safe_rift_hop:ToolTip("pkp_safe_rift_hop_tip")
	ui.elusive_phase_stall = g_elusive:Switch("pkp_elusive_phase_stall", true, K.SPELLS.phase.icon)
	ui.elusive_phase_stall:ToolTip("pkp_elusive_phase_stall_tip")
	ui.elusive_auto_exit = g_elusive:Switch("pkp_elusive_auto_exit", true, K.SPELLS.jaunt.icon)
	ui.elusive_auto_exit:ToolTip("pkp_elusive_auto_exit_tip")
	ui.elusive_exit_hp = g_elusive:Slider("pkp_elusive_exit_hp", 0, 85, 25, "%d%%")
	ui.elusive_exit_hp:Icon("\u{f004}")
	ui.elusive_exit_hp:ToolTip("pkp_elusive_exit_hp_tip")
	ui.elusive_use_windwaker = g_elusive:Switch("pkp_elusive_use_windwaker", true, K.ITEMS.wind_waker.icon)
	ui.elusive_use_windwaker:ToolTip("pkp_elusive_use_windwaker_tip")
	ui.eul_anti_setup = g_elusive:Switch("pkp_eul_anti_setup", true, K.ITEMS.eul.icon)
	ui.eul_anti_setup:ToolTip("pkp_eul_anti_setup_tip")
	ui.pos_threat_blink = g_elusive:Switch("pkp_pos_threat_blink", true, K.ITEMS.blink.icon)
	ui.pos_threat_blink:ToolTip("pkp_pos_threat_blink_tip")
	ui.pos_hg_fog = g_elusive:Switch("pkp_pos_hg_fog", true, "\u{f06e}")
	ui.pos_hg_fog:ToolTip("pkp_pos_hg_fog_tip")
	ui.pos_anti_cluster_rift = g_elusive:Switch("pkp_pos_anti_cluster_rift", true, K.SPELLS.rift.icon)
	ui.pos_anti_cluster_rift:ToolTip("pkp_pos_anti_cluster_rift_tip")
	ui.pos_threat_spacing = g_elusive:Switch("pkp_pos_threat_spacing", true, "\u{f337}")
	ui.pos_threat_spacing:ToolTip("pkp_pos_threat_spacing_tip")
	ui.pre_phase_facing = g_elusive:Switch("pkp_pre_phase_facing", true, K.SPELLS.phase.icon)
	ui.pre_phase_facing:ToolTip("pkp_pre_phase_facing_tip")
	ui.triangle_kite = g_elusive:Switch("pkp_triangle_kite", true, "\u{f021}")
	ui.triangle_kite:ToolTip("pkp_triangle_kite_tip")
	ui.off_target_control = g_elusive:Switch("pkp_off_target_control", true, K.ITEMS.hex.icon)
	ui.off_target_control:ToolTip("pkp_off_target_control_tip")
	ui.flank_refresher = g_elusive:Switch("pkp_flank_refresher", true, K.ITEMS.refresher.icon)
	ui.flank_refresher:ToolTip("pkp_flank_refresher_tip")
	ui.reengage_timer = g_elusive:Switch("pkp_reengage_timer", true, K.ITEMS.bkb.icon)
	ui.reengage_timer:ToolTip("pkp_reengage_timer_tip")

	ui.coil_key = g_combo:Bind("pkp_coil_key", Enum.ButtonCode.KEY_NONE, K.SPELLS.coil.icon)
	ui.coil_key:ToolTip("pkp_coil_key_tip")
	ui.coil_key:Properties(L("pkp_bind_coil"))
	ui.coil_cursor_lock = g_combo:Switch("pkp_coil_cursor_lock", true, "\u{f245}")
	ui.coil_cursor_lock:ToolTip("pkp_coil_cursor_lock_tip")

	ui.poke_key = g_combo:Bind("pkp_poke_key", Enum.ButtonCode.KEY_NONE, K.SPELLS.orb.icon)
	ui.poke_key:ToolTip("pkp_poke_key_tip")
	ui.poke_key:Properties(L("pkp_bind_poke"))

	ui.combo_abilities = g_combo:MultiSelect("pkp_combo_abilities", {
		{ K.SPELLS.orb.menu, K.SPELLS.orb.icon, true },
		{ K.SPELLS.rift.menu, K.SPELLS.rift.icon, true },
		{ K.SPELLS.coil.menu, K.SPELLS.coil.icon, true },
		{ K.SPELLS.jaunt.menu, K.SPELLS.jaunt.icon, true },
		{ K.SPELLS.phase.menu, K.SPELLS.phase.icon, true },
	}, true)
	ui.combo_abilities:Icon("\u{f0d0}")
	ui.combo_abilities:ToolTip("pkp_combo_abilities_tip")

	ui.coil_min_combo = g_combo:Slider("pkp_coil_min_combo", 1, 5, 1, "%d")
	ui.coil_min_combo:Image(K.SPELLS.coil.icon)
	ui.coil_min_combo:ToolTip("pkp_coil_min_combo_tip")

	ui.aoe_cluster = g_combo:Switch("pkp_aoe_cluster", true, "\u{f0c0}")
	ui.aoe_cluster:ToolTip("pkp_aoe_cluster_tip")

	ui.jaunt_chase = g_combo:Switch("pkp_jaunt_chase", true, K.SPELLS.jaunt.icon)
	ui.jaunt_chase:ToolTip("pkp_jaunt_chase_tip")

	ui.shield_smart = g_combo:Switch("pkp_shield_smart", true, "\u{f3ed}")
	ui.shield_smart:ToolTip("pkp_shield_smart_tip")

	ui.umbrella_synergy = g_combo:Switch("pkp_umbrella_synergy", true, "\u{f0e8}")
	ui.umbrella_synergy:ToolTip("pkp_umbrella_synergy_tip")

	-- Items Group (EXACT invoker_pro.lua parity!)
	ui.items_enable = g_items:Switch("pkp_items_enable", true, "\u{f1de}")
	ui.items_enable:ToolTip("pkp_items_enable_tip")
	local g_cond = ui.items_enable:Gear("pkp_gear_items")

	ui.bkb_enemies = g_cond:Slider("pkp_bkb_enemies", 1, 5, 2, "%d")
	ui.bkb_enemies:Icon("\u{f0c0}")
	ui.bkb_enemies:ToolTip("pkp_bkb_enemies_tip")

	ui.bkb_hp = g_cond:Slider("pkp_bkb_hp", 10, 90, 45, "%d%%")
	ui.bkb_hp:Icon("\u{f004}")
	ui.bkb_hp:ToolTip("pkp_bkb_hp_tip")

	ui.self_items_outside = g_cond:Switch("pkp_self_items_outside", true, "\u{f3ed}")
	ui.self_items_outside:ToolTip("pkp_self_items_outside_tip")

	ui.auto_wand_faerie = g_cond:Switch("pkp_auto_wand_faerie", true, "panorama/images/items/magic_wand_png.vtex_c")
	ui.auto_wand_faerie:ToolTip("pkp_auto_wand_faerie_tip")

	ui.wand_hp_pct = g_cond:Slider("pkp_wand_hp_pct", 5, 50, 22, "%d%%")
	ui.wand_hp_pct:Icon("\u{f004}")

	ui.hex_no_overlap = g_cond:Switch("pkp_hex_no_overlap", true, "\u{f017}")
	ui.hex_no_overlap:ToolTip("pkp_hex_no_overlap_tip")

	ui.root_in_hex = g_cond:Switch("pkp_root_in_hex", false, K.ITEMS.atos.icon)
	ui.root_in_hex:ToolTip("pkp_root_in_hex_tip")

	ui.mhammer_ctrl = g_cond:Switch("pkp_mhammer_ctrl", true, "\u{f0e7}")
	ui.mhammer_ctrl:ToolTip("pkp_mhammer_ctrl_tip")

	ui.refresher_min_cd = g_cond:Slider("pkp_refresher_min_cd", 1, 4, 2, "%d")
	ui.refresher_min_cd:Icon("\u{f021}")
	ui.refresher_min_cd:ToolTip("pkp_refresher_min_cd_tip")

	ui.blink_mode = g_cond:Combo("pkp_blink_mode", { "pkp_blink_off", "pkp_blink_init", "pkp_blink_smart" }, 2)
	ui.blink_mode:Icon("\u{f0e7}")
	ui.blink_mode:ToolTip("pkp_blink_mode_tip")

	ui.blink_safe_dist = g_cond:Slider("pkp_blink_safe_dist", 0, 350, 115, "%d")
	ui.blink_safe_dist:Icon("\u{f337}")
	ui.blink_safe_dist:ToolTip("pkp_blink_safe_dist_tip")

	local off_list = {}
	for _, id in ipairs(K.OFF_ORDER) do
		local d = K.ITEMS[id]
		off_list[#off_list + 1] = { d.menu, d.icon, id ~= "eul" and id ~= "wind_waker" }
	end
	ui.items = g_items:MultiSelect("pkp_off_items", off_list, false)
	ui.items:Icon("\u{f009}")
	ui.items:ToolTip("pkp_off_items_tip")
	ui.items:DragAllowed(true)

	local def_list = {}
	for _, id in ipairs(K.DEF_ORDER) do
		local d = K.ITEMS[id]
		def_list[#def_list + 1] = {
			d.menu,
			d.icon,
			id == "bkb" or id == "lotus" or id == "manta" or id == "mjollnir" or id == "blade_mail" or id == "bloodstone",
		}
	end
	ui.self_items = g_items:MultiSelect("pkp_self_items", def_list, false)
	ui.self_items:Icon("\u{f3ed}")
	ui.self_items:ToolTip("pkp_self_items_tip")
	ui.self_items:DragAllowed(true)

	local link_list = {}
	for _, id in ipairs(K.LINK_ORDER) do
		local d = K.ITEMS[id]
		link_list[#link_list + 1] = {
			d.menu,
			d.icon,
			id == "force_staff" or id == "caduceus" or id == "hurricane_pike" or id == "atos"
				or id == "eul" or id == "wind_waker" or id == "nullifier" or id == "diffusal"
				or id == "disperser" or id == "halberd" or id == "orchid" or id == "bloodthorn",
		}
	end
	ui.linkens = g_items:MultiSelect("pkp_linkens", link_list, false)
	ui.linkens:Image("panorama/images/items/sphere_png.vtex_c")
	ui.linkens:ToolTip("pkp_linkens_tip")
	ui.linkens:DragAllowed(true)

	ui.neutrals_enable = g_items:Switch("pkp_neutrals_enable", true, "\u{f005}")
	ui.neutrals_enable:ToolTip("pkp_neutrals_enable_tip")
	local g_neu = ui.neutrals_enable:Gear("pkp_gear_neutrals")
	ui.neutral_save_hp = g_neu:Slider("pkp_neutral_save_hp", 10, 85, 45, "%d%%")
	ui.neutral_save_hp:Icon("\u{f004}")
	ui.fallen_sky_ctrl = g_neu:Switch("pkp_fallen_sky_ctrl", true, K.ITEMS.fallen_sky.icon)
	ui.fallen_sky_ctrl:ToolTip("pkp_fallen_sky_ctrl_tip")

	local noff_list = {}
	for _, id in ipairs(K.NEUTRAL_OFF_ORDER) do
		local d = K.ITEMS[id]
		noff_list[#noff_list + 1] = { d.menu, d.icon, true }
	end
	ui.neutral_off = g_items:MultiSelect("pkp_neutral_off", noff_list, false)
	ui.neutral_off:Icon("\u{f0e7}")
	ui.neutral_off:DragAllowed(true)

	local ndef_list = {}
	for _, id in ipairs(K.NEUTRAL_DEF_ORDER) do
		local d = K.ITEMS[id]
		ndef_list[#ndef_list + 1] = { d.menu, d.icon, id ~= "flicker" }
	end
	ui.neutral_def = g_items:MultiSelect("pkp_neutral_def", ndef_list, false)
	ui.neutral_def:Icon("\u{f3ed}")
	ui.neutral_def:DragAllowed(true)

	-- Escape & Mobility Group
	ui.escape_key = g_escape:Bind("pkp_escape_key", Enum.ButtonCode.KEY_NONE, "\u{f70c}")
	ui.escape_key:ToolTip("pkp_escape_key_tip")
	ui.escape_key:Properties(L("pkp_bind_escape"))

	ui.fountain_jaunt_key = g_escape:Bind("pkp_fountain_jaunt_key", Enum.ButtonCode.KEY_NONE, "panorama/images/items/tpscroll_png.vtex_c")
	ui.fountain_jaunt_key:ToolTip("pkp_fountain_jaunt_key_tip")
	ui.fountain_jaunt_key:Properties(L("pkp_bind_fountain_jaunt"))

	ui.wave_clear_key = g_escape:Bind("pkp_wave_clear_key", Enum.ButtonCode.KEY_NONE, K.SPELLS.orb.icon)
	ui.wave_clear_key:ToolTip("pkp_wave_clear_key_tip")
	ui.wave_clear_key:Properties(L("pkp_bind_wave_clear"))

	ui.escape_dir = g_escape:Combo("pkp_escape_dir", { "pkp_dir_fountain", "pkp_dir_cursor", "pkp_dir_away" }, 0)
	ui.escape_dir:Icon("\u{f124}")
	ui.escape_dir:ToolTip("pkp_escape_dir_tip")

	local esc_list = {}
	for _, id in ipairs(K.ESCAPE_ITEMS_ORDER) do
		local d = K.ITEMS[id]
		esc_list[#esc_list + 1] = { d.menu, d.icon, true }
	end
	ui.escape_items = g_escape:MultiSelect("pkp_escape_items", esc_list, false)
	ui.escape_items:Icon("\u{f3ed}")
	ui.escape_items:ToolTip("pkp_escape_items_tip")
	ui.escape_items:DragAllowed(true)

	ui.escape_phase_blink = g_escape:Switch("pkp_escape_phase_blink", true, K.ITEMS.blink.icon)
	ui.escape_phase_blink:ToolTip("pkp_escape_phase_blink_tip")

	ui.escape_facing_blink = g_escape:Switch("pkp_escape_facing_blink", true, "\u{f0e7}")
	ui.escape_facing_blink:ToolTip("pkp_escape_facing_blink_tip")

	ui.escape_auto_jaunt = g_escape:Switch("pkp_escape_auto_jaunt", true, K.SPELLS.jaunt.icon)
	ui.escape_auto_jaunt:ToolTip("pkp_escape_auto_jaunt_tip")

	-- Auto Update Group (Main Settings -> Right, matching Invoker Pro)
	local g_upd = p_main:Create("pkp_group_update", Enum.GroupSide.Right)
	ui.upd_mode = g_upd:Combo("pkp_upd_mode", { "pkp_upd_m_ask", "pkp_upd_m_auto", "pkp_upd_m_off" }, 0)
	ui.upd_mode:Icon("\u{f021}")
	ui.upd_mode:ToolTip("pkp_upd_mode_tip")
	ui.upd_status = g_upd:Label("pkp_upd_status_lbl", "\u{f05a}")
	ui.upd_check = g_upd:Button("pkp_upd_check", function() end)
	ui.upd_check:Icon("\u{f019}")
	ui.upd_check:ToolTip("pkp_upd_check_tip")
	ui.upd_changelog = g_upd:Button("pkp_upd_changelog", function() end)
	ui.upd_changelog:Icon("\u{f15c}")
	ui.upd_changelog:ToolTip("pkp_upd_changelog_tip")
	ui.upd_reload = g_upd:Button("pkp_upd_reload", function() end)
	ui.upd_reload:Icon("\u{f2f1}")
	ui.upd_reload:ToolTip("pkp_upd_reload_tip")
	ui.upd_reload:Visible(false)

	-- 2. Auto Usage
	local p_auto = tab:Create("Auto Usage")
	local g_coil = p_auto:Create("pkp_group_coil", Enum.GroupSide.Left)
	local g_int = p_auto:Create("pkp_group_interrupt", Enum.GroupSide.Left)
	local g_dodge = p_auto:Create("pkp_group_dodge", Enum.GroupSide.Right)
	local g_orb = p_auto:Create("pkp_group_orb", Enum.GroupSide.Right)

	ui.auto_coil = g_coil:Switch("pkp_auto_coil", false, K.SPELLS.coil.icon)
	ui.auto_coil:ToolTip("pkp_auto_coil_tip")
	ui.auto_coil_min = g_coil:Slider("pkp_auto_coil_min", 1, 5, 3, "%d")
	ui.auto_coil_min:Icon("\u{f0c0}")
	ui.auto_coil_hp = g_coil:Slider("pkp_auto_coil_hp", 0, 80, 20, "%d%%")
	ui.auto_coil_hp:Icon("\u{f004}")
	ui.auto_coil_blink = g_coil:Switch("pkp_auto_coil_blink", true, K.ITEMS.blink.icon)
	local g_coil_blink = ui.auto_coil_blink:Gear("pkp_gear_coil_blink")
	ui.auto_coil_need_escape = g_coil_blink:Switch("pkp_auto_coil_need_escape", true, "\u{f3ed}")
	ui.auto_coil_need_escape:ToolTip("pkp_auto_coil_need_escape_tip")
	ui.auto_coil_safe_blink = g_coil_blink:Switch("pkp_auto_coil_safe_blink", true, K.ITEMS.blink.icon)
	ui.auto_coil_safe_blink:ToolTip("pkp_auto_coil_safe_blink_tip")
	ui.auto_coil_rift = g_coil:Switch("pkp_auto_coil_rift", true, K.SPELLS.rift.icon)
	ui.auto_coil_block = g_coil:Switch("pkp_auto_coil_block", true, "\u{f05e}")
	ui.auto_coil_block:ToolTip("pkp_auto_coil_block_tip")
	ui.auto_coil_safe_rift = g_coil:Switch("pkp_auto_coil_safe_rift", true, K.SPELLS.rift.icon)
	ui.auto_coil_safe_rift:ToolTip("pkp_auto_coil_safe_rift_tip")
	ui.auto_coil_auto_escape = g_coil:Switch("pkp_auto_coil_auto_escape", true, K.SPELLS.orb.icon)
	ui.auto_coil_auto_escape:ToolTip("pkp_auto_coil_auto_escape_tip")
	ui.auto_coil_break = g_coil:Switch("pkp_auto_coil_break", true, K.ITEMS.force_staff.icon)
	ui.auto_coil_break:ToolTip("pkp_auto_coil_break_tip")

	ui.auto_interrupt = g_int:Switch("pkp_auto_interrupt", true, "\u{f0e7}")
	ui.auto_interrupt:ToolTip("pkp_auto_interrupt_tip")
	ui.interrupt_tp = g_int:Switch("pkp_interrupt_tp", true, "\u{f3c5}")
	ui.interrupt_channels = g_int:Switch("pkp_interrupt_channels", true, "\u{f05e}")
	ui.interrupt_tools = g_int:MultiSelect("pkp_interrupt_tools", {
		{ K.ITEMS.hex.menu, K.ITEMS.hex.icon, true },
		{ K.ITEMS.eul.menu, K.ITEMS.eul.icon, true },
		{ K.ITEMS.abyssal.menu, K.ITEMS.abyssal.icon, true },
		{ K.ITEMS.atos.menu, K.ITEMS.atos.icon, true },
		{ K.ITEMS.gleipnir.menu, K.ITEMS.gleipnir.icon, true },
		{ K.SPELLS.coil.menu, K.SPELLS.coil.icon, false },
		{ K.ITEMS.orchid.menu, K.ITEMS.orchid.icon, true },
	}, true)
	ui.interrupt_tools:Icon("\u{f0d0}")
	ui.interrupt_tools:DragAllowed(true)
	ui.auto_rift_storm = g_int:Switch("pkp_auto_rift_storm", true, K.SPELLS.rift.icon)
	ui.auto_rift_storm:ToolTip("pkp_auto_rift_storm_tip")

	ui.auto_ks = g_int:Switch("pkp_auto_ks", true, "\u{f54c}")
	ui.auto_ks:ToolTip("pkp_auto_ks_tip")
	ui.ks_tools = g_int:MultiSelect("pkp_ks_tools", {
		{ K.ITEMS.dagon.menu, K.ITEMS.dagon.icon, true },
		{ K.SPELLS.rift.menu, K.SPELLS.rift.icon, true },
		{ K.ITEMS.shiva.menu, K.ITEMS.shiva.icon, true },
		{ K.ITEMS.ethereal.menu, K.ITEMS.ethereal.icon, true },
		{ K.SPELLS.orb.menu, K.SPELLS.orb.icon, true },
		{ K.SPELLS.coil.menu, K.SPELLS.coil.icon, false },
	}, true)
	ui.ks_tools:Icon("\u{f0e7}")
	ui.ks_tools:DragAllowed(true)

	ui.auto_dodge = g_dodge:Switch("pkp_auto_dodge", true, K.SPELLS.phase.icon)
	ui.auto_dodge:ToolTip("pkp_auto_dodge_tip")
	ui.dodge_spells = g_dodge:Switch("pkp_dodge_spells", true, "\u{f0e7}")
	ui.dodge_linear = g_dodge:Switch("pkp_dodge_linear", true, "\u{f124}")
	ui.dodge_sidestep = g_dodge:Switch("pkp_dodge_sidestep", true, "\u{f554}")
	ui.dodge_sidestep:ToolTip("pkp_dodge_sidestep_tip")
	ui.dodge_turn_wheel = g_dodge:Switch("pkp_dodge_turn_wheel", true, "\u{f2f1}")
	ui.dodge_turn_wheel:ToolTip("pkp_dodge_turn_wheel_tip")
	ui.dodge_anim = g_dodge:Switch("pkp_dodge_anim", true, "\u{f071}")
	ui.dodge_anim:ToolTip("pkp_dodge_anim_tip")
	ui.dodge_lethal = g_dodge:Switch("pkp_dodge_lethal", true, "\u{f3ed}")
	ui.dodge_lethal:ToolTip("pkp_dodge_lethal_tip")
	ui.dodge_puckish = g_dodge:Switch("pkp_dodge_puckish", false, "\u{f004}")
	ui.dodge_puckish:ToolTip("pkp_dodge_puckish_tip")
	ui.dodge_puckish_hp = g_dodge:Slider("pkp_dodge_puckish_hp", 10, 95, 65, "%d%%")
	ui.dodge_puckish_hp:Icon("\u{f004}")
	ui.dodge_lead_ms = g_dodge:Slider("pkp_dodge_lead_ms", 40, 280, 140, "%d ms")
	ui.dodge_lead_ms:Icon("\u{f017}")
	ui.dodge_lead_ms:ToolTip("pkp_dodge_lead_ms_tip")
	ui.dodge_quick_release = g_dodge:Switch("pkp_dodge_quick_release", true, "\u{f04e}")
	ui.dodge_quick_release:ToolTip("pkp_dodge_quick_release_tip")
	ui.dodge_use_eul = g_dodge:Switch("pkp_dodge_use_eul", true, K.ITEMS.eul.icon)
	ui.dodge_use_eul:ToolTip("pkp_dodge_use_eul_tip")

	ui.orb_max_range = g_orb:Switch("pkp_orb_max_range", true, K.ITEMS.blink.icon)
	ui.orb_max_range:ToolTip("pkp_orb_max_range_tip")
	ui.orb_auto_jaunt_expire = g_orb:Switch("pkp_orb_auto_jaunt_expire", true, K.SPELLS.jaunt.icon)
	ui.orb_auto_jaunt_expire:ToolTip("pkp_orb_auto_jaunt_expire_tip")
	ui.orb_auto_jaunt_manual = g_orb:Switch("pkp_orb_auto_jaunt_manual", false, K.SPELLS.orb.icon)
	ui.orb_auto_jaunt_manual:ToolTip("pkp_orb_auto_jaunt_manual_tip")
	ui.orb_auto_jaunt_low = g_orb:Switch("pkp_orb_auto_jaunt_low", true, K.SPELLS.jaunt.icon)
	ui.orb_auto_jaunt_low:ToolTip("pkp_orb_auto_jaunt_low_tip")
	ui.orb_panic_hp = g_orb:Slider("pkp_orb_panic_hp", 5, 60, 35, "%d%%")
	ui.orb_panic_hp:Icon("\u{f004}")

	-- 3. Panel Settings
	local p_panels = tab:Create("Panel Settings")
	local g_vis = p_panels:Create("pkp_group_visuals", Enum.GroupSide.Left)

	ui.vis_enable = g_vis:Switch("pkp_vis_enable", true, "\u{f06e}")
	ui.vis_enable:ToolTip("pkp_vis_enable_tip")

	ui.vis_coil_best = g_vis:Switch("pkp_vis_coil_best", true, K.SPELLS.coil.icon)
	ui.vis_coil_best:ToolTip("pkp_vis_coil_best_tip")
	ui.vis_coil_color = g_vis:ColorPicker("pkp_vis_coil_color", Color(120, 210, 255, 220), "\u{f53f}")

	ui.vis_orb = g_vis:Switch("pkp_vis_orb", true, K.SPELLS.orb.icon)
	ui.vis_orb:ToolTip("pkp_vis_orb_tip")

	ui.vis_phase = g_vis:Switch("pkp_vis_phase", true, K.SPELLS.phase.icon)
	ui.vis_phase:ToolTip("pkp_vis_phase_tip")

	ui.vis_tether = g_vis:Switch("pkp_vis_tether", true, K.SPELLS.coil.icon)
	ui.vis_tether:ToolTip("pkp_vis_tether_tip")

	ui.vis_killable = g_vis:Switch("pkp_vis_killable", true, "\u{f54c}")
	ui.vis_killable:ToolTip("pkp_vis_killable_tip")

	ui.vis_blink_cd = g_vis:Switch("pkp_vis_blink_cd", true, K.ITEMS.blink.icon)
	ui.vis_blink_cd:ToolTip("pkp_vis_blink_cd_tip")

	-- 4. Additional Settings (exact Invoker Pro layout, adapted for Puck)
	local p_extra = tab:Create("Additional Settings")
	local g_tgt = p_extra:Create("pkp_group_target", Enum.GroupSide.Left)
	local g_hr = p_extra:Create("pkp_group_hitrun", Enum.GroupSide.Right)
	local g_unt = p_extra:Create("pkp_group_units", Enum.GroupSide.Left)
	local g_hud = p_extra:Create("pkp_group_hud_ind", Enum.GroupSide.Right)

	ui.target_style = g_tgt:Combo("pkp_target_style", { "pkp_target_locked", "pkp_target_free" }, 0)
	ui.target_style:Icon("\u{f05b}")
	ui.target_style:ToolTip("pkp_target_style_tip")
	ui.target_radius = g_tgt:Slider("pkp_target_radius", 500, 2200, 1200, "%d")
	ui.target_radius:Icon("\u{f1ce}")
	ui.target_radius:ToolTip("pkp_target_radius_tip")

	ui.target_indicator = g_tgt:Switch("pkp_target_indicator", true, "\u{f06e}")
	local g_tind = ui.target_indicator:Gear("pkp_gear_target_ind")
	ui.target_ind_size = g_tind:Slider("pkp_target_ind_size", 12, 44, 22, "%d")
	ui.target_ind_size:Icon("\u{f065}")
	ui.target_ind_alpha = g_tind:Slider("pkp_target_ind_alpha", 25, 100, 100, "%d%%")
	ui.target_ind_alpha:Icon("\u{f042}")
	ui.target_ind_color = g_tind:ColorPicker("pkp_target_ind_color", Color(117, 240, 255, 220), "\u{f53f}")

	ui.target_tracer = g_tgt:Switch("pkp_target_tracer", true, "\u{f124}")
	ui.target_tracer:ToolTip("pkp_target_tracer_tip")
	ui.target_works_on = g_tgt:MultiSelect("pkp_target_works_on", {
		{ "Illusions", "panorama/images/spellicons/naga_siren_mirror_image_png.vtex_c", false },
		{ "Clones", "panorama/images/spellicons/meepo_divided_we_stand_png.vtex_c", true },
		{ "Spirit Bear", "panorama/images/spellicons/lone_druid_spirit_bear_png.vtex_c", true },
	}, true)
	ui.target_works_on:Icon("\u{f0c0}")
	ui.target_works_on:ToolTip("pkp_target_works_on_tip")
	ui.target_unsafe = g_tgt:Switch("pkp_target_unsafe", false, "\u{f071}")
	ui.target_unsafe:ToolTip("pkp_target_unsafe_tip")

	ui.hitrun = g_hr:Switch("pkp_hitrun", true, "\u{f70c}")
	ui.hitrun:ToolTip("pkp_hitrun_tip")
	ui.attack_in_combo = g_hr:Switch("pkp_attack_in_combo", true, "\u{f0e7}")
	ui.attack_in_combo:ToolTip("pkp_attack_in_combo_tip")
	ui.move_style = g_hr:Combo("pkp_move_style", { "pkp_move_enemy", "pkp_move_cursor", "pkp_move_none" }, 0)
	ui.move_style:Icon("\u{f4d7}")
	ui.move_style:ToolTip("pkp_move_style_tip")
	ui.no_target_mode = g_hr:Combo("pkp_no_target_mode", { "pkp_no_target_move", "pkp_no_target_idle" }, 0)
	ui.no_target_mode:Icon("\u{f245}")
	ui.no_target_mode:ToolTip("pkp_no_target_mode_tip")
	ui.keep_distance = g_hr:Slider("pkp_keep_distance", 0, 100, 65, "%d%%")
	ui.keep_distance:Icon("\u{f337}")
	ui.keep_distance:ToolTip("pkp_keep_distance_tip")
	ui.kiting = g_hr:Switch("pkp_kiting", false, "\u{f70c}")
	ui.kiting:ToolTip("pkp_kiting_tip")

	ui.unit_control = g_unt:Switch("pkp_unit_control", true, "\u{f0c0}")
	ui.unit_control:ToolTip("pkp_unit_control_tip")
	ui.unit_types = g_unt:MultiSelect("pkp_unit_types", {
		{ "Illusions", "panorama/images/items/manta_png.vtex_c", true },
		{ "Summons", "panorama/images/items/demonicon_png.vtex_c", true },
	}, true)
	ui.unit_types:Icon("\u{f0c0}")
	ui.unit_attack = g_unt:Switch("pkp_unit_attack", true, "\u{f0e7}")

	ui.inv_item_badges = g_hud:Switch("pkp_inv_item_badges", true, "\u{f06e}")
	ui.inv_item_badges:ToolTip("pkp_inv_item_badges_tip")
	ui.inv_hotkey_toggle = g_hud:Switch("pkp_inv_hotkey_toggle", false, "\u{f11c}")
	ui.inv_hotkey_toggle:ToolTip("pkp_inv_hotkey_toggle_tip")
	ui.inv_ctrl_toggle = g_hud:Switch("pkp_inv_ctrl_toggle", false, "\u{f023}")
	ui.inv_ctrl_toggle:ToolTip("pkp_inv_ctrl_toggle_tip")

	local function is_hero_ok_for_binds()
		if Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
			and Heroes and type(Heroes.GetLocal) == "function" then
			local me = Heroes.GetLocal()
			if me and Entity and type(Entity.IsEntity) == "function" and Entity.IsEntity(me)
				and NPC and type(NPC.GetUnitName) == "function" then
				return NPC.GetUnitName(me) == K.HERO_NAME
			end
		end
		return true
	end

	local function refresh_disabled()
		local on = ui.enable:Get()
		local binds_on = on and is_hero_ok_for_binds()
		local items_on = on and ui.items_enable:Get()
		local neu_on = on and ui.neutrals_enable:Get()
		local coil_on = on and ui.auto_coil:Get()
		local dodge_on = on and ui.auto_dodge:Get()
		local int_on = on and ui.auto_interrupt:Get()
		local ks_on = on and ui.auto_ks:Get()
		local inv_on = on and ui.inv_item_badges:Get()
		local hr_on = on and ui.hitrun:Get()

		ui.debug:Disabled(not on)
		ui.manual_pause:Disabled(not on)
		ui.fog_combo_time:Disabled(not on)
		ui.keep_phase:Disabled(not on)
		ui.combo_key:Disabled(not binds_on)
		ui.coil_key:Disabled(not binds_on)
		ui.poke_key:Disabled(not binds_on)
		ui.full_dmg_eblade_first:Disabled(not on)
		ui.scepter_coil_first:Disabled(not on)
		ui.scepter_block_eblade:Disabled(not on)
		ui.elusive_phase_stall:Disabled(not on)
		ui.elusive_auto_exit:Disabled(not on)
		ui.elusive_exit_hp:Disabled(not on)
		ui.elusive_use_windwaker:Disabled(not on)
		ui.eul_anti_setup:Disabled(not on)
		ui.safe_rift_hop:Disabled(not on)
		ui.pos_threat_blink:Disabled(not on)
		ui.pos_hg_fog:Disabled(not on)
		ui.pos_anti_cluster_rift:Disabled(not on)
		ui.pos_threat_spacing:Disabled(not on)
		ui.pre_phase_facing:Disabled(not on)
		ui.triangle_kite:Disabled(not on)
		ui.off_target_control:Disabled(not on)
		ui.flank_refresher:Disabled(not on)
		ui.reengage_timer:Disabled(not on)
		ui.combo_abilities:Disabled(not on)
		ui.coil_min_combo:Disabled(not on)
		ui.coil_cursor_lock:Disabled(not on)
		ui.aoe_cluster:Disabled(not on)
		ui.jaunt_chase:Disabled(not on)
		ui.shield_smart:Disabled(not on)
		ui.umbrella_synergy:Disabled(not on)

		ui.items_enable:Disabled(not on)
		ui.bkb_enemies:Disabled(not items_on)
		ui.bkb_hp:Disabled(not items_on)
		ui.self_items_outside:Disabled(not items_on)
		ui.auto_wand_faerie:Disabled(not on)
		ui.wand_hp_pct:Disabled(not on or not ui.auto_wand_faerie:Get())
		ui.hex_no_overlap:Disabled(not items_on)
		ui.root_in_hex:Disabled(not items_on)
		ui.mhammer_ctrl:Disabled(not items_on)
		ui.refresher_min_cd:Disabled(not items_on)
		ui.blink_mode:Disabled(not items_on)
		ui.blink_safe_dist:Disabled(not items_on or ui.blink_mode:Get() == 0)
		ui.items:Disabled(not items_on)
		ui.self_items:Disabled(not items_on)
		ui.linkens:Disabled(not items_on)

		ui.neutrals_enable:Disabled(not on)
		ui.neutral_save_hp:Disabled(not neu_on)
		ui.fallen_sky_ctrl:Disabled(not neu_on)
		ui.neutral_off:Disabled(not neu_on)
		ui.neutral_def:Disabled(not neu_on)

		ui.escape_key:Disabled(not binds_on)
		ui.fountain_jaunt_key:Disabled(not binds_on)
		ui.wave_clear_key:Disabled(not binds_on)
		ui.escape_dir:Disabled(not on)
		ui.escape_items:Disabled(not on)
		ui.escape_phase_blink:Disabled(not on)
		ui.escape_facing_blink:Disabled(not on or not ui.escape_phase_blink:Get())
		ui.escape_auto_jaunt:Disabled(not on)

		ui.auto_coil:Disabled(not on)
		local coil_blink_on = coil_on and ui.auto_coil_blink:Get()
		ui.auto_coil_min:Disabled(not coil_on)
		ui.auto_coil_hp:Disabled(not coil_on)
		ui.auto_coil_blink:Disabled(not coil_on)
		ui.auto_coil_rift:Disabled(not coil_on)
		ui.auto_coil_block:Disabled(not coil_on)
		ui.auto_coil_need_escape:Disabled(not coil_blink_on)
		ui.auto_coil_safe_blink:Disabled(not coil_blink_on)
		ui.auto_coil_safe_rift:Disabled(not coil_on)
		ui.auto_coil_auto_escape:Disabled(not coil_on)
		ui.auto_coil_break:Disabled(not on)

		ui.auto_interrupt:Disabled(not on)
		ui.interrupt_tp:Disabled(not int_on)
		ui.interrupt_channels:Disabled(not int_on)
		ui.interrupt_tools:Disabled(not int_on)
		ui.auto_rift_storm:Disabled(not on)

		ui.auto_ks:Disabled(not on)
		ui.ks_tools:Disabled(not ks_on)

		ui.auto_dodge:Disabled(not on)
		ui.dodge_spells:Disabled(not dodge_on)
		ui.dodge_linear:Disabled(not dodge_on)
		ui.dodge_sidestep:Disabled(not dodge_on)
		ui.dodge_turn_wheel:Disabled(not dodge_on)
		ui.dodge_anim:Disabled(not dodge_on)
		ui.dodge_lethal:Disabled(not dodge_on)
		ui.dodge_puckish:Disabled(not dodge_on)
		ui.dodge_puckish_hp:Disabled(not dodge_on or not ui.dodge_puckish:Get())
		ui.dodge_lead_ms:Disabled(not dodge_on)
		ui.dodge_quick_release:Disabled(not dodge_on)
		ui.dodge_use_eul:Disabled(not dodge_on)

		ui.orb_max_range:Disabled(not on)
		ui.orb_auto_jaunt_expire:Disabled(not on)
		ui.orb_auto_jaunt_manual:Disabled(not on)
		ui.orb_auto_jaunt_low:Disabled(not on)
		ui.orb_panic_hp:Disabled(not on or not ui.orb_auto_jaunt_low:Get())

		ui.inv_item_badges:Disabled(not on)
		ui.inv_hotkey_toggle:Disabled(not inv_on)
		ui.inv_ctrl_toggle:Disabled(not inv_on)

		local vis_on = on and ui.vis_enable:Get()
		ui.vis_enable:Disabled(not on)
		ui.vis_coil_best:Disabled(not vis_on)
		ui.vis_coil_color:Disabled(not vis_on or not ui.vis_coil_best:Get())
		ui.vis_orb:Disabled(not vis_on)
		ui.vis_phase:Disabled(not vis_on)
		ui.vis_tether:Disabled(not vis_on)
		ui.vis_killable:Disabled(not vis_on)
		ui.vis_blink_cd:Disabled(not vis_on)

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

		ui.hitrun:Disabled(not on)
		ui.attack_in_combo:Disabled(not on)
		ui.move_style:Disabled(not on)
		ui.no_target_mode:Disabled(not on)
		ui.keep_distance:Disabled(not hr_on)
		ui.kiting:Disabled(not hr_on)

		local unt_on = on and ui.unit_control:Get()
		ui.unit_control:Disabled(not on)
		ui.unit_types:Disabled(not unt_on)
		ui.unit_attack:Disabled(not unt_on)
	end

	ui.refresh_disabled = refresh_disabled
	ui.enable:SetCallback(refresh_disabled)
	ui.items_enable:SetCallback(refresh_disabled)
	ui.auto_wand_faerie:SetCallback(refresh_disabled)
	ui.neutrals_enable:SetCallback(refresh_disabled)
	ui.blink_mode:SetCallback(refresh_disabled)
	ui.elusive_auto_exit:SetCallback(refresh_disabled)
	ui.escape_phase_blink:SetCallback(refresh_disabled)
	ui.auto_coil:SetCallback(refresh_disabled)
	ui.auto_coil_blink:SetCallback(refresh_disabled)
	ui.auto_interrupt:SetCallback(refresh_disabled)
	ui.auto_ks:SetCallback(refresh_disabled)
	ui.auto_dodge:SetCallback(refresh_disabled)
	ui.dodge_puckish:SetCallback(refresh_disabled)
	ui.orb_auto_jaunt_low:SetCallback(refresh_disabled)
	ui.inv_item_badges:SetCallback(refresh_disabled)
	ui.vis_enable:SetCallback(refresh_disabled)
	ui.vis_coil_best:SetCallback(refresh_disabled)
	ui.target_indicator:SetCallback(refresh_disabled)
	ui.target_tracer:SetCallback(refresh_disabled)
	ui.hitrun:SetCallback(refresh_disabled)
	ui.unit_control:SetCallback(refresh_disabled)
	refresh_disabled()
end

-- ============================================================================
-- Runtime State & Render Cache
-- ============================================================================
local state = {
	enemies = {}, -- [unit] = tracked kinematics, debuffs, shields, fog pos
	locked_target = nil,
	preview_target = nil,
	was_in_combo = false,
	last_game_time = nil,
	combo_last_target = nil,
	combo_engaged = false,
	ww_after_jaunt_until = 0,
	eblade_flight = nil, -- { target, impact_at }
	safe_casts = 0,
	safe_used = {},
	item_cast_cd = {},
	cached_extra_units = {},
	cached_extra_at = 0,
	manual_orb_cast_at = 0,
	manual_orb_dir = nil,
	pending_cast = nil, -- { id, ent, cd, started_at, until_at, target, pos, start_pos, is_chan, saw_channel, from_phase }
	pending_vec_orb = nil, -- { ent, cast_pos, fast, started_at, send_at, expire_at }
	pending_linken = nil, -- { ent, cd, target, is_proj, started_at, until_at }
	phase_needs_stop = false,
	last_jaunt_cast_at = 0,
	last_self_item_at = 0,
	last_neutral_save_at = 0,
	last_manual_t = 0,
	last_auto_tick = -1,
	last_move_at = 0,
	last_move_pos = nil,
	last_attack_at = 0,
	last_atk_launch_at = 0,
	last_atk_target = nil,
	last_unit_order_at = 0,
	last_blink_mode = 2,
	block_orders_until = 0,
	grenade_target_cd = {},
	hex_flight = nil,
	eul_flight = nil,
	atos_flight = nil,
	orb = nil,
	last_orb_cd = 0,
	last_orb_cast_at = 0,
	coil_cast_at = 0,
	coil_cast_pos = nil,
	coil_combo_cast_at = 0,
	auto_scepter_phase_at = 0,
	combo_orb_thrown_at = 0,
	escape_orb_thrown_at = 0,
	wave_clear_orb_thrown_at = 0,
	last_orb_is_curved = false,
	builtin_puck_widget = nil,
	builtin_puck_conflict = false,
	builtin_puck_chk_at = -99,
	last_binds_hero_ok = nil,
	last_orb_vec_end = nil,
	refresher_after_flank_until = 0,
	off_target_cc_at = 0,
	last_pre_face_at = 0,
	last_flank_angle = nil,
	last_flank_target = nil,
	pos_towers = {},
	hazard_zones_scan = {},
	pos_hazards_at = 0,
	particle_hazards = {},
	wheel_hazards = {},
	wheel_fallback_pt = nil,
	wheel_fallback_until = 0,
	storm_ball_units = {},
	sk_burrow_prev_cd = {},
	vs_pulse_prev = {},
	centaur_stomp_prev_cd = {},
	last_sidestep_at = 0,
	last_wheel_turn_at = 0,
	wheel_block_attack_until = 0,
	last_storm_rift_at = 0,
	reincarnations = {},
	escape_blinked_at = 0,
	escape_jaunted_at = 0,
	escape_invis_at = 0,
	was_in_escape = false,
	poke_no_coil = false,
	poke_orb_thrown_at = 0,
	poke_exit_phase = false,
	fountain_jaunt = nil,
	fountain_cache = nil,
	dodge_phase_until = 0,
	dodge_release_until = 0,
	post_phase_fast_until = 0,
	last_dodge_tick = 0,
	last_dodge_phase_at = 0,
	orb_particles = {},
	targeted_projs = {},
	linear_projs = {},
	loc_projs = {},
	delayed_impacts = {},
	particle_dodges = {},
	mod_dodges = {},
	dynamic_cast_cache = {},
	last_summon_cast_scan = 0,
	anim_threats = {},
	phase_casts = {},
	best_coil = nil,
	best_coil_at = 0,
	last_wand_at = 0,
	last_coil_break_at = 0,
	killable_cache = {},
	killable_cache_at = 0,
	sit_cache = nil,
	wave_cache_pos = nil,
	wave_cache_towers = {},
	wave_cache_at = 0,
	auto_coil_pending_until = 0,
	auto_coil_escape_until = 0,
	auto_coil_phase_at = 0,
	auto_coil_phase_dur = 0,
	jaunted_orb_handle = nil,
	in_auto_coil_exec = false,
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
	coil_img = nil,
	orb_img = nil,
	phase_img = nil,
	tp_img = nil,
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
-- Helpers: Math, Queue, Kinematics, Entity & Item Engine
-- ============================================================================
local H = {}

function H.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function H.dbg(msg)
	if ui.debug and ui.debug:Get() and Log and type(Log.Write) == "function" then
		Log.Write("[puck_pro] " .. tostring(msg))
	end
end

function H.dbg_throttled(key, interval, msg)
	if not (ui.debug and ui.debug:Get() and Log and type(Log.Write) == "function") then return end
	local t = H.now()
	if (t - (state.dbg_cd[key] or -999)) >= (interval or 0.5) then
		state.dbg_cd[key] = t
		Log.Write("[puck_pro] " .. tostring(msg))
	end
end

function H.format_pos_tags(tags)
	if not tags then return "" end
	local parts = {}
	if tags.hg then parts[#parts + 1] = "HG" end
	if tags.trees then parts[#parts + 1] = "TREES" end
	if tags.wall then parts[#parts + 1] = "WALL" end
	if tags.anti_cluster then parts[#parts + 1] = "ANTI_CLUSTER" end
	if tags.triangle then parts[#parts + 1] = "TRIANGLE" end
	if tags.spacing then parts[#parts + 1] = "SPACING" end
	if tags.hazard then parts[#parts + 1] = "HAZARD_AVOID" end
	return table.concat(parts, "+")
end

function H.now()
	if GameRules and type(GameRules.GetGameTime) == "function" then
		return GameRules.GetGameTime()
	end
	return os.clock()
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

function H.atan2(y, x)
	if math.atan2 then return math.atan2(y, x) end
	if x > 0 then return math.atan(y / x)
	elseif x < 0 and y >= 0 then return math.atan(y / x) + math.pi
	elseif x < 0 and y < 0 then return math.atan(y / x) - math.pi
	elseif x == 0 and y > 0 then return math.pi * 0.5
	elseif x == 0 and y < 0 then return -math.pi * 0.5
	end
	return 0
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
			if fl >= 0.001 then
				dx, dy = fx, fy
			else
				dx, dy = 1, 0
			end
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
	local radii = { 85, 160 }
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
	if not ent or type(flag) ~= "number" then return false end
	if not Ability or type(Ability.GetBehavior) ~= "function" then return false end
	if Entity and type(Entity.IsAbility) == "function" and not Entity.IsAbility(ent) then return false end
	local raw = Ability.GetBehavior(ent)
	if type(raw) ~= "number" then return false end
	local raw_i = math.floor(raw)
	local flag_i = math.floor(flag)
	if _VERSION == "Lua 5.1" and bit and type(bit.band) == "function" then
		local res_b = bit.band(raw_i, flag_i)
		return type(res_b) == "number" and res_b ~= 0
	end
	return (raw_i & flag_i) ~= 0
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

function H.is_puck(hero)
	if not hero or not Entity.IsEntity(hero) then return false end
	return NPC.GetUnitName(hero) == K.HERO_NAME
end

function H.get_me()
	if not Engine.IsInGame() then return nil end
	local me = Heroes.GetLocal()
	if not me or not Entity.IsAlive(me) then return nil end
	if not H.is_puck(me) then return nil end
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

function H.is_phased(me)
	return NPC.HasModifier(me, "modifier_puck_phase_shift")
end

function H.is_self_cycloned(me)
	return NPC.HasModifier(me, "modifier_eul_cyclone")
		or NPC.HasModifier(me, "modifier_windwaker")
		or NPC.HasModifier(me, "modifier_wind_waker")
		or NPC.HasModifier(me, "modifier_windwaker_cyclone")
end

function H.self_cyclone_remaining(me)
	local mods = NPC.GetModifiers(me)
	if not mods then return 0 end
	local now = H.now()
	local best = 0
	for i = 1, #mods do
		local mn = Modifier.GetName(mods[i])
		if mn and K.CYCLONE_MODS[mn] then
			local rem = (Modifier.GetDieTime(mods[i]) or 0) - now
			if rem > best then best = rem end
		end
	end
	return best
end

function H.get_forward(unit)
	if not unit or not Entity.GetRotation then return nil end
	local rot = Entity.GetRotation(unit)
	if not rot then return nil end
	return rot:GetForward():Normalized()
end

function H.is_facing_pos(unit, target_pos, min_dot)
	if not unit or not target_pos then return true end
	local up = Entity.GetAbsOrigin(unit)
	if not up then return true end
	local tx, ty, tl = H.norm2d(target_pos.x - up.x, target_pos.y - up.y)
	if tl < 25 then return true end
	local fwd = H.get_forward(unit)
	if not fwd then return true end
	return (fwd.x * tx + fwd.y * ty) >= (min_dot or 0.72)
end

function H.phase_remaining(me)
	local mod = NPC.GetModifier(me, "modifier_puck_phase_shift")
	if not mod then return 0 end
	return math.max(0, (Modifier.GetDieTime(mod) or 0) - H.now())
end

function H.phase_duration(me)
	local phase_ent = select(1, H.get_action_entity(me, "phase"))
	local dur = 0
	if phase_ent and Ability.GetLevelSpecialValueFor then
		dur = Ability.GetLevelSpecialValueFor(phase_ent, "duration") or 0
	end
	if dur <= 0.1 and phase_ent and Ability.GetLevel then
		local lvl = Ability.GetLevel(phase_ent) or 0
		local fallback = { 1.0, 1.75, 2.5, 3.25 }
		dur = fallback[H.clamp(lvl, 1, 4)] or 3.25
	end
	if dur <= 0.1 then dur = 3.25 end
	return dur
end

function H.is_hero_channelling(me)
	if not me or not NPC.IsChannellingAbility(me) then return false end
	-- Phase Shift itself is a channelling ability; ALWAYS check is_phased first so nil GetChannellingAbility never blocks Phase Shift exits!
	if H.is_phased(me) then
		return false
	end
	if NPC.GetChannellingAbility then
		local ca = NPC.GetChannellingAbility(me)
		if ca and Ability.GetName(ca) == K.SPELLS.phase.ability then
			return false
		end
	end
	return true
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

function H.is_manual_paused(now)
	local pause = ui.manual_pause:Get() or 0
	if pause <= 0 then return false end
	return (now - state.last_manual_t) < pause
end

-- Dynamic fountain finder (matches invoker_pro.lua; works in Normal, Turbo & Demo Hero!)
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

function H.has_coil_bkb_pierce(me)
	-- Patch 7.41/7.42a: Lv25 Dream Coil BKB-pierce talent was replaced with -30s Dream Coil CD.
	-- Rely strictly on the ability's own pierces_debuff_immunity special value so Coil is never wasted into active BKB!
	local coil = NPC.GetAbility(me, K.SPELLS.coil.ability)
	if coil and (Ability.GetLevelSpecialValueFor(coil, "pierces_debuff_immunity") or 0) > 0 then
		return true
	end
	return false
end

function H.get_coil_duration(me)
	local coil = NPC.GetAbility(me, K.SPELLS.coil.ability)
	if not coil then return 5.5 end
	local dur = Ability.GetLevelSpecialValueFor(coil, "coil_duration") or 0
	if dur > 0 then return dur end
	local lvl = Ability.GetLevel(coil) or 1
	local tbl = { 5.0, 5.5, 6.0 }
	return tbl[lvl] or 5.5
end

-- ============================================================================
-- Exact invoker_pro.lua HUD Item Toggle + Entity & Range Resolution
-- ============================================================================
function H.find_item_by_menu(menu_name)
	local id = K.ITEM_BY_MENU[menu_name]
	if id then
		return id, K.ITEMS[id]
	end
	return nil, nil
end

function H.is_hud_item_enabled(id, kind)
	local def = K.ITEMS[id]
	if not def then return false end
	if kind == "blink" or id == "blink" then
		return ui.items_enable:Get() and ui.blink_mode:Get() > 0
	elseif kind == "neu_off" then
		return ui.neutrals_enable:Get() and ui.neutral_off:Get(def.menu)
	elseif kind == "neu_def" then
		return ui.neutrals_enable:Get() and ui.neutral_def:Get(def.menu)
	elseif def.neutral then
		return ui.neutrals_enable:Get() and (ui.neutral_off:Get(def.menu) or ui.neutral_def:Get(def.menu))
	elseif kind == "def" or id == "bkb" or id == "lotus" or id == "glimmer" or id == "ghost"
		or id == "bloodstone" or id == "blade_mail" or id == "manta" or id == "pipe"
		or id == "crimson" or id == "solar" or id == "mjollnir" or id == "crellas_crozier" then
		return ui.items_enable:Get() and ui.self_items:Get(def.menu)
	end
	return ui.items_enable:Get() and ui.items:Get(def.menu)
end

function H.toggle_hud_item(id, kind)
	local def = K.ITEMS[id]
	if not def then return end
	if kind == "blink" or id == "blink" then
		if not ui.items_enable:Get() or ui.blink_mode:Get() == 0 then
			if not ui.items_enable:Get() then ui.items_enable:Set(true) end
			if ui.blink_mode:Get() == 0 then
				ui.blink_mode:Set(state.last_blink_mode or 2)
			end
		else
			state.last_blink_mode = ui.blink_mode:Get()
			ui.blink_mode:Set(0)
		end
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
	elseif kind == "def" then
		if not ui.items_enable:Get() then
			ui.items_enable:Set(true)
			ui.self_items:Set(def.menu, true)
		else
			ui.self_items:Set(def.menu, not ui.self_items:Get(def.menu))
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
			local nm = def.names[i]
			local it = NPC.GetItem(me, nm, true)
			if it and Item.IsItemEnabled(it) then
				return it, def, id
			end
		end
		-- Substring fallback across active inventory slots 0..5 (handles Valve internal ID variants for new 7.42a items!)
		if def.match_pats then
			for slot = 0, 5 do
				local it = NPC.GetItemByIndex(me, slot)
				if it and Item.IsItemEnabled(it) then
					local nn = (Ability.GetName(it) or ""):lower()
					for pi = 1, #def.match_pats do
						if nn:find(def.match_pats[pi], 1, true) then
							return it, def, id
						end
					end
				end
			end
		end
		-- Fallback for neutral slot 16 if NPC.GetItem misses a neutral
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

function H.is_leashed(unit)
	if not unit then return false end
	local ms = Enum.ModifierState
	return ms.MODIFIER_STATE_TETHERED ~= nil and NPC.HasState(unit, ms.MODIFIER_STATE_TETHERED)
end

function H.is_rooted_or_leashed(unit)
	if not unit then return false end
	return NPC.HasState(unit, Enum.ModifierState.MODIFIER_STATE_ROOTED) or H.is_leashed(unit)
end

function H.is_hard_disabled(unit, phased)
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
	if (not phased) and NPC.HasState(unit, ms.MODIFIER_STATE_OUT_OF_GAME) then
		return true
	end
	return false
end

function H.can_cast_action(me, id, allow_in_phase)
	local ent, def = H.get_action_entity(me, id)
	if not ent or not def then return false, nil, def end
	local now = H.now()
	if state.item_cast_cd and (state.item_cast_cd[ent] or 0) > now then
		return false, ent, def
	end
	local mana = NPC.GetMana(me)
	local phased = H.is_phased(me)
	if H.is_hard_disabled(me, phased) then
		return false, ent, def
	end
	if K.SPELLS[id] then
		if id ~= "jaunt" and Ability.GetLevel(ent) <= 0 then return false, ent, def end
		if id == "jaunt" and H.is_rooted_or_leashed(me) then return false, ent, def end
		if id ~= "jaunt" and Ability.IsHidden(ent) then return false, ent, def end
		if id == "jaunt" then
			if (now - (state.last_jaunt_cast_at or 0)) < 0.14 then return false, ent, def end
			local orb_age = state.orb and (now - (state.orb.cast_time or now)) or 99
			local active_j = Ability.IsActivated(ent) or (state.orb ~= nil and orb_age >= 0.06 and orb_age <= 0.40)
			if not active_j then return false, ent, def end
		else
			if not Ability.IsActivated(ent) then return false, ent, def end
		end
		if Ability.GetCooldown(ent) > 0.05 then return false, ent, def end
		if mana < Ability.GetManaCost(ent) then return false, ent, def end
		if NPC.IsSilenced(me) then
			return false, ent, def
		end
		if phased and not allow_in_phase and id ~= "jaunt" then
			return false, ent, def
		end
		return true, ent, def
	else
		if Item.RequiresCharges(ent) and Item.GetCurrentCharges(ent) <= 0 then
			return false, ent, def
		end
		if Ability.GetCooldown(ent) > 0.05 then return false, ent, def end
		if mana < Ability.GetManaCost(ent) then return false, ent, def end
		if id == "bloodslinger" and Entity.GetHealth(me) <= 120 then return false, ent, def end
		if (id == "blink" or id == "fallen_sky" or id == "flicker" or id == "harpoon") and H.is_rooted_or_leashed(me) then
			return false, ent, def
		end
		if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then
			return false, ent, def
		end
		-- While phased (OUT_OF_GAME + CHANNELLED), Ability.IsCastable returns false even for instant Phase-Shift Blink/items!
		if phased and not allow_in_phase then
			return false, ent, def
		end
		if not (phased and allow_in_phase) then
			if not Ability.IsCastable(ent, mana) then return false, ent, def end
		end
		return true, ent, def
	end
end

function H.get_aoe_bonus(me)
	if NPC.GetModifierProperty and Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_AOE_BONUS_CONSTANT then
		return NPC.GetModifierProperty(me, Enum.ModifierFunction.MODIFIER_PROPERTY_AOE_BONUS_CONSTANT) or 0
	end
	return 0
end

function H.get_blink_max_range(me, ent)
	local bonus = (me and NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(me)) or 0
	local br = (ent and Ability.GetLevelSpecialValueFor(ent, "blink_range")) or 0
	if br > 0 then
		return br + bonus
	end
	local an = (ent and Ability.GetName(ent)) or ""
	if an == "item_arcane_blink" then
		return 1400 + bonus
	end
	local r = (ent and Ability.GetCastRange(ent)) or 0
	if r > 200 and r <= 3000 then
		if bonus > 0 and r <= 1205 then
			return r + bonus
		end
		return r
	end
	return 1200 + bonus
end

-- Accurate cast range resolution across spells, Blink, Shiva, Veil, Crella's Crozier & items
function H.spell_cast_range(me, ent, def, id)
	if id == "rift" then
		local max_d = ent and Ability.GetLevelSpecialValueFor(ent, "max_distance") or 350
		if max_d <= 0 then max_d = 350 end
		return max_d + (NPC.GetCastRangeBonus(me) or 0)
	elseif id == "blink" then
		return H.get_blink_max_range(me, ent)
	elseif id == "shiva" then
		local br = ent and Ability.GetLevelSpecialValueFor(ent, "blast_radius") or 0
		if br > 0 then
			return br + H.get_aoe_bonus(me)
		end
		return (def and def.range or 840) + H.get_aoe_bonus(me)
	elseif id == "crellas_crozier" or id == "veil" then
		local r = ent and Ability.GetCastRange(ent) or 0
		if r <= 0 then r = def and def.range or 850 end
		return r + H.get_aoe_bonus(me)
	end
	local r = ent and Ability.GetCastRange(ent) or 0
	if r <= 0 then
		r = def and def.range or 0
	end
	return r
end

function H.get_rift_stats(me, rift)
	local max_dist = rift and Ability.GetLevelSpecialValueFor(rift, "max_distance") or 350
	if max_dist <= 0 then max_dist = 350 end
	local radius = rift and Ability.GetLevelSpecialValueFor(rift, "radius") or 400
	if radius <= 0 then radius = 400 end
	return max_dist + (NPC.GetCastRangeBonus(me) or 0), radius + H.get_aoe_bonus(me)
end

function H.get_coil_stats(me, coil)
	local cr = H.spell_cast_range(me, coil, K.SPELLS.coil, "coil")
	if cr <= 0 then cr = 750 end
	local radius = coil and Ability.GetLevelSpecialValueFor(coil, "coil_radius") or 375
	if radius <= 0 then radius = 375 end
	return cr, radius + H.get_aoe_bonus(me)
end

function H.is_blink_ready(me, allow_in_phase)
	if not ui.items_enable:Get() or ui.blink_mode:Get() == 0 then return false, nil end
	if H.is_rooted_or_leashed(me) then return false, nil end
	local ok, ent = H.can_cast_action(me, "blink", allow_in_phase)
	return ok == true, ent
end

function H.spell_amp(me)
	local base = (NPC.GetBaseSpellAmp and NPC.GetBaseSpellAmp(me)) or 0
	local mod_amp = 0
	if NPC.GetModifierProperty and Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE then
		mod_amp = mod_amp + (NPC.GetModifierProperty(me, Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE) or 0)
	end
	if NPC.GetModifierPropertyHighest and Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE_UNIQUE then
		mod_amp = mod_amp + (NPC.GetModifierPropertyHighest(me, Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE_UNIQUE) or 0)
	end
	local pct = (mod_amp ~= 0) and mod_amp or base
	if pct > 1.0 then pct = pct / 100.0 end
	return H.clamp(pct, 0, 2.5)
end

function H.ethereal_raw_damage(caster)
	if not caster or not Entity.IsHero(caster) then return 180 end
	local total_stats = (Hero.GetStrengthTotal(caster) or 0)
		+ (Hero.GetAgilityTotal(caster) or 0)
		+ (Hero.GetIntellectTotal(caster) or 0)
	-- Patch 7.42: Base 50 + 100% of caster's total attributes, amplified by Ethereal's +30% magic vulnerability
	return (50 + total_stats) * 1.30
end

function H.magic_damage_to(me, target, raw_dmg, is_eblade)
	if raw_dmg <= 0 then return 0 end
	local amp = H.spell_amp(me)
	local mult = NPC.GetMagicalArmorDamageMultiplier(target) or 0.75
	local dmg = raw_dmg * (1.0 + amp) * mult
	if (not is_eblade) and (NPC.HasModifier(target, "modifier_item_ethereal_blade_ethereal") or NPC.HasModifier(target, "modifier_ghost_state")) then
		dmg = dmg * 1.30
	end
	local barriers = NPC.GetBarriers and NPC.GetBarriers(target) or nil
	if type(barriers) == "table" then
		local absorb = 0
		if barriers.magic and barriers.magic.current then absorb = absorb + barriers.magic.current end
		if barriers.all and barriers.all.current then absorb = absorb + barriers.all.current end
		dmg = math.max(0, dmg - absorb)
	end
	return dmg
end

function H.is_eblade_in_flight(target, now)
	local ef = state.eblade_flight
	if not ef then return false end
	if now >= ef.impact_at or not ef.target or not Entity.IsEntity(ef.target) or not Entity.IsAlive(ef.target) then
		state.eblade_flight = nil
		return false
	end
	if not Entity.IsDormant(ef.target) and NPC.HasModifier(ef.target, "modifier_item_ethereal_blade_ethereal") then
		state.eblade_flight = nil
		return false
	end
	return ef.target == target
end

function H.can_magic_kill_now(me, target, tr)
	if not target or not tr or tr.dormant or tr.immune or tr.invuln or tr.out_of_game then return false end
	if H.has_any_mod(target, K.NO_KS_MODS) or H.has_any_mod(target, K.DMG_REDUCE_MODS) then return false end
	local hp = Entity.GetHealth(target)
	if hp <= 0 then return false end
	local mp = Entity.GetAbsOrigin(me)
	local tp = H.target_pos(target, tr)
	local dist = (mp and tp) and H.dist2d(mp, tp) or 9999
	local mana_left = NPC.GetMana(me) or 0

	local raw_sum = 0
	local has_eb = false
	if H.is_hud_item_enabled("ethereal", "off") and not tr.linken and not tr.lotus then
		local ok_eb, eb_ent = H.can_cast_action(me, "ethereal", true)
		local cost_eb = (eb_ent and Ability.GetManaCost(eb_ent)) or 0
		if ok_eb and eb_ent and mana_left >= cost_eb and dist <= H.spell_cast_range(me, eb_ent, K.ITEMS.ethereal, "ethereal") then
			raw_sum = raw_sum + H.ethereal_raw_damage(me)
			mana_left = mana_left - cost_eb
			has_eb = true
		end
	end
	local amp_mult = has_eb and 1.30 or 1.0
	if H.is_hud_item_enabled("dagon", "off") and not tr.linken and not tr.lotus then
		local ok_dg, dg_ent = H.can_cast_action(me, "dagon", true)
		local cost_dg = (dg_ent and Ability.GetManaCost(dg_ent)) or 0
		if ok_dg and dg_ent and mana_left >= cost_dg and dist <= H.spell_cast_range(me, dg_ent, K.ITEMS.dagon, "dagon") then
			local iname = Ability.GetName(dg_ent) or ""
			local lvl = tonumber(iname:match("_(%d)$")) or 1
			raw_sum = raw_sum + (K.DAGON_DAMAGE[lvl] or 400) * amp_mult
			mana_left = mana_left - cost_dg
		end
	end
	if ui.combo_abilities:Get(K.SPELLS.rift.menu) then
		local ok_r, r_ent = H.can_cast_action(me, "rift", true)
		local cost_r = (r_ent and Ability.GetManaCost(r_ent)) or 0
		if ok_r and r_ent and mana_left >= cost_r then
			local r_dist, r_rad = H.get_rift_stats(me, r_ent)
			if dist <= r_dist + r_rad then
				raw_sum = raw_sum + (Ability.GetLevelSpecialValueFor(r_ent, "damage") or 0) * amp_mult
				mana_left = mana_left - cost_r
			end
		end
	end
	if ui.combo_abilities:Get(K.SPELLS.orb.menu) and not state.orb then
		local ok_o, o_ent = H.can_cast_action(me, "orb", true)
		local cost_o = (o_ent and Ability.GetManaCost(o_ent)) or 0
		if ok_o and o_ent and mana_left >= cost_o and dist <= 1350 then
			raw_sum = raw_sum + (Ability.GetLevelSpecialValueFor(o_ent, "damage") or 0) * amp_mult
			mana_left = mana_left - cost_o
		end
	end
	if H.is_hud_item_enabled("shiva", "off") then
		local ok_sh, sh_ent = H.can_cast_action(me, "shiva", true)
		local cost_sh = (sh_ent and Ability.GetManaCost(sh_ent)) or 0
		if ok_sh and sh_ent and mana_left >= cost_sh and dist <= 820 then
			local sh_raw = Ability.GetLevelSpecialValueFor(sh_ent, "blast_damage") or 0
			if sh_raw <= 0 then sh_raw = 225 end
			raw_sum = raw_sum + sh_raw * amp_mult
		end
	end
	return H.magic_damage_to(me, target, raw_sum, has_eb) >= (hp * 1.05)
end

function H.compute_smart_escape_orb_pos(me, mp, esc_pos, target, tp)
	local fwd = H.get_forward(me)
	local ex, ey, elen = H.norm2d(esc_pos.x - mp.x, esc_pos.y - mp.y)
	if elen < 5 then
		if fwd then
			local fx, fy, fl = H.norm2d(fwd.x, fwd.y)
			if fl >= 0.001 then ex, ey = fx, fy else ex, ey = 1, 0 end
		else
			ex, ey = 1, 0
		end
	end

	-- Score candidate angles around escape vector so Escape Orb avoids flying straight into other enemies!
	local angles = { 0, 0.45, -0.45, 0.90, -0.90 }
	local best_dx, best_dy = ex, ey
	local best_score = -1e9
	for i = 1, #angles do
		local a = angles[i]
		local ca, sa = math.cos(a), math.sin(a)
		local dx = ex * ca - ey * sa
		local dy = ex * sa + ey * ca
		-- Slight preference for straight escape direction
		local score = -math.abs(a) * 180
		local end_x = mp.x + dx * 1650
		local end_y = mp.y + dy * 1650
		-- Penalize paths that pass close to enemies or end near enemies
		for h, htr in pairs(state.enemies) do
			if htr.alive and not htr.dormant and htr.pos then
				local vx = htr.pos.x - mp.x
				local vy = htr.pos.y - mp.y
				local proj = vx * dx + vy * dy
				if proj > 150 and proj < 1850 then
					local perp = math.abs(vx * (-dy) + vy * dx)
					if perp < 420 then
						-- Other enemies along the escape path are dangerous (they can camp Jaunt!)
						local weight = (h == target) and 0.35 or 1.0
						score = score - (420 - perp) * 2.2 * weight
					end
				end
				local ed_end = math.sqrt((end_x - htr.pos.x) ^ 2 + (end_y - htr.pos.y) ^ 2)
				if ed_end < 650 then
					score = score - (650 - ed_end) * 1.8
				end
			end
		end
		if score > best_score then
			best_score = score
			best_dx, best_dy = dx, dy
		end
	end

	-- Bonus: if the straight escape vector is already clear and passes through the target, aim right through them
	if best_dx == ex and best_dy == ey and target and tp then
		local td = H.dist2d(mp, tp)
		if td >= 25 and td <= 900 then
			local tx, ty, tl = H.norm2d(tp.x - mp.x, tp.y - mp.y)
			if tl >= 0.001 and (ex * tx + ey * ty) >= 0.85 then
				return H.extend2d(mp, tp, 1550, fwd)
			end
		end
	end

	local gx = mp.x + best_dx * 1550
	local gy = mp.y + best_dy * 1550
	return Vector(gx, gy, H.ground_z(gx, gy, mp.z))
end

function H.should_cast_refresher(me, target, tr, dist, now, allow_in_phase)
	if not ui.items_enable:Get() or not H.is_hud_item_enabled("refresher", "off") then return false, nil end
	if not target or not tr or tr.dormant or tr.invuln or tr.out_of_game then return false, nil end
	if dist > 950 or Entity.GetHealth(target) <= 280 then return false, nil end
	if H.is_eblade_in_flight(target, now) then return false, nil end

	local ok_ref, ref = H.can_cast_action(me, "refresher", allow_in_phase == true)
	if not ok_ref or not ref then return false, nil end
	local ref_cost = Ability.GetManaCost(ref) or 325
	if ref_cost <= 0 then
		local rname = Ability.GetName(ref) or ""
		if rname ~= "item_refresher_shard" then ref_cost = 325 end
	end
	if NPC.GetMana(me) < (ref_cost + 200) then return false, nil end

	-- Single-target guard: NEVER use Refresher on a lone target if Dream Coil was not cast (not on CD)
	local c_ab = H.get_action_entity(me, "coil")
	local coil_on_cd = c_ab ~= nil and Ability.GetLevel(c_ab) > 0 and Ability.GetCooldown(c_ab) > 5.0
	local nearby_targets = 1
	local tp = H.target_pos(target, tr)
	if tp then
		for h, htr in pairs(state.enemies) do
			if h ~= target and htr.alive and not htr.dormant and htr.pos and H.is_real_enemy_hero(h)
				and H.dist2d(tp, htr.pos) <= 550 then
				nearby_targets = nearby_targets + 1
			end
		end
	end
	if nearby_targets <= 1 and not coil_on_cd then
		return false, nil
	end

	local on_cd = 0
	local keys = { "coil", "rift", "orb", "hex", "bloodthorn", "orchid", "dagon", "ethereal", "shiva" }
	for i = 1, #keys do
		local ent = H.get_action_entity(me, keys[i])
		if ent and Ability.GetCooldown(ent) > 2.0 then
			on_cd = on_cd + 1
		end
	end
	if on_cd < (ui.refresher_min_cd:Get() or 2) then return false, nil end

	local h_it = H.get_action_entity(me, "hex")
	local d_it = H.get_action_entity(me, "dagon")
	local bt_it = H.get_action_entity(me, "bloodthorn")
	local bkb_it = H.get_action_entity(me, "bkb")
	local anchor_cd = coil_on_cd
		or (h_it and Ability.GetCooldown(h_it) > 3.0)
		or (d_it and Ability.GetCooldown(d_it) > 3.0)
		or (bt_it and Ability.GetCooldown(bt_it) > 3.0)
		or (bkb_it and Ability.GetCooldown(bkb_it) > 5.0)
	if not anchor_cd then return false, nil end

	return true, ref
end

-- ============================================================================
-- Enemy State & Real Velocity Tracker (modeled on invoker_pro.lua)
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
	if is_illu and not is_tempest then
		return ui.target_works_on:Get("Illusions")
	end
	if is_meepo or is_tempest then
		return ui.target_works_on:Get("Clones")
	end
	if is_bear then
		return ui.target_works_on:Get("Spirit Bear")
	end
	return is_hero
end

local function decode_cc_bits(raw_es)
	if type(raw_es) ~= "number" then return false, false, false end
	local ms = Enum and Enum.ModifierState
	if not ms then return false, false, false end
	local s_bit = type(ms.MODIFIER_STATE_STUNNED) == "number" and ms.MODIFIER_STATE_STUNNED or nil
	local h_bit = type(ms.MODIFIER_STATE_HEXED) == "number" and ms.MODIFIER_STATE_HEXED or nil
	local r_bit = type(ms.MODIFIER_STATE_ROOTED) == "number" and ms.MODIFIER_STATE_ROOTED or nil
	local n = math.floor(raw_es)
	if bit and type(bit.band) == "function" and type(bit.rshift) == "function" then
		return (s_bit ~= nil and bit.band(bit.rshift(n, s_bit), 1) ~= 0) or false,
			(h_bit ~= nil and bit.band(bit.rshift(n, h_bit), 1) ~= 0) or false,
			(r_bit ~= nil and bit.band(bit.rshift(n, r_bit), 1) ~= 0) or false
	end
	return (s_bit ~= nil and ((n >> s_bit) & 1) ~= 0) or false,
		(h_bit ~= nil and ((n >> h_bit) & 1) ~= 0) or false,
		(r_bit ~= nil and ((n >> r_bit) & 1) ~= 0) or false
end

function H.update_enemies(me, now)
	local my_team = Entity.GetTeamNum(me)
	local seen = {}
	local units = {}
	local unit_seen = {}

	-- Primary source: Heroes.GetAll() (exact invoker_pro.lua / counter_items.lua pattern; 100% reliable in matches & Demo Hero)
	for _, h in ipairs(Heroes.GetAll() or {}) do
		if h and not H.same_entity(h, me) and Entity.GetTeamNum(h) ~= my_team then
			units[#units + 1] = h
			unit_seen[h] = true
		end
	end

	-- Periodic lightweight scan for Lone Druid Spirit Bear & Demo Hero Target Dummy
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
			seen[u] = true
			local tr = state.enemies[u]
			if not tr then
				tr = { vx = 0, vy = 0, last_t = now, zigzag_until = 0 }
				state.enemies[u] = tr
			end

			local prev_alive = tr.alive
			local alive = Entity.IsAlive(u)
			local dormant = Entity.IsDormant(u)
			-- Detect Aegis / Wraith King Reincarnation transition on death!
			if prev_alive == true and (not alive) and tr.pos and H.is_real_enemy_hero(u) then
				if tr.has_aegis or (NPC.HasAegis and NPC.HasAegis(u)) then
					state.reincarnations[u] = { unit = u, pos = H.copy_vec(tr.pos), finish_at = now + 5.0, is_wk = false }
					tr.has_aegis = false
				elseif tr.wk_reinc_ready then
					state.reincarnations[u] = { unit = u, pos = H.copy_vec(tr.pos), finish_at = now + 3.0, is_wk = true }
					tr.wk_reinc_ready = false
				end
			elseif alive and (not dormant) and state.reincarnations[u] then
				local inv_now = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
				local oog_now = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
				if (not inv_now) and (not oog_now) then
					state.reincarnations[u] = nil
				end
			end
			tr.alive = alive
			tr.dormant = dormant

			if alive and not dormant then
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
							local old_spd = math.sqrt((tr.vx or 0) * (tr.vx or 0) + (tr.vy or 0) * (tr.vy or 0))
							if old_spd > 120 and speed > 120 then
								local dot = (tr.vx * nvx + tr.vy * nvy) / (old_spd * speed)
								if dot < 0.35 then
									tr.zigzag_until = now + 0.55
								end
							end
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

				local cyclone_end, hard_end, cc_end, reflect_end, bkb_end, coil_end = 0, 0, 0, 0, 0, 0
				local is_hex, is_coiled, lotus, mirror, channel_tp, channel_spell = false, false, false, false, false, false
				local channel_name = ""
				local mods = NPC.GetModifiers(u)
				if mods then
					for m_i = 1, #mods do
						local m = mods[m_i]
						local mname = Modifier.GetName(m) or ""
						local die_t = Modifier.GetDieTime(m) or 0
						if mname == "modifier_teleporting" then
							channel_tp = true
						end
						if (K.CYCLONE_MODS[mname] or K.BANISH_MODS[mname]) and die_t > cyclone_end then
							cyclone_end = die_t
						end
						if K.REFLECT_MODS[mname] then
							lotus = true
							if die_t > reflect_end then reflect_end = die_t end
						end
						if mname == "modifier_black_king_bar_immune" and die_t > bkb_end then
							bkb_end = die_t
						end
						if mname == "modifier_puck_coiled" or mname == "modifier_puck_dream_coil"
							or mname == "modifier_puck_coiled_stun" or mname:find("puck_coil", 1, true) then
							is_coiled = true
							if die_t > coil_end then coil_end = die_t end
						end
						local raw_es = Modifier.GetState(m)
						if type(raw_es) == "number" and raw_es ~= 0 then
							local m_stun, m_hex, m_root = decode_cc_bits(raw_es)
							if m_hex then is_hex = true end
							if (m_stun or m_hex) and die_t > hard_end then hard_end = die_t end
							if (m_stun or m_hex or m_root) and die_t > cc_end then cc_end = die_t end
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
						channel_name = ch_nm
					end
				end
				if not channel_tp then
					local np_tp = NPC.GetAbility(u, "furion_teleportation")
					if np_tp and Ability.IsInAbilityPhase(np_tp) then
						channel_tp = true
					end
				end
				if NPC.IsMirrorProtected and NPC.IsMirrorProtected(u) then
					mirror = true
					lotus = true
					reflect_end = math.max(reflect_end, now + 0.5)
				end
				if tr.immune and bkb_end <= now and NPC and type(NPC.GetStatesDuration) == "function"
					and type(K.IMMUNE_STATE_MAP) == "table" and Entity.IsEntity(u) then
					local st_d = NPC.GetStatesDuration(u, K.IMMUNE_STATE_MAP)
					if type(st_d) == "table" then
						local d1 = st_d[Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE] or 0
						local d2 = st_d[Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE] or 0
						local max_imm = math.max(type(d1) == "number" and d1 or 0, type(d2) == "number" and d2 or 0)
						if max_imm > 0 then
							bkb_end = now + max_imm
						end
					end
				end
				if (tr.stunned or is_hex or tr.nightmared) and not tr.invuln and not tr.out_of_game and hard_end <= now then
					hard_end = now + 0.45
					if cc_end < hard_end then cc_end = hard_end end
				elseif tr.rooted and not tr.invuln and not tr.out_of_game and cc_end <= now then
					cc_end = now + 0.45
				end

				local is_casting = channel_spell or false
				if not is_casting then
					for a_i = 0, 5 do
						local ab = NPC.GetAbilityByIndex(u, a_i)
						if ab and Ability.IsInAbilityPhase(ab) then
							is_casting = true
							break
						end
					end
				end

				if (not tr.setup_stun_at) or now < tr.setup_stun_at or (now - tr.setup_stun_at) >= 0.15 then
					tr.setup_stun_at = now
					local has_ss = false
					local has_nuke = false
					local melee_r = 0
					local close_r = 0
					local saver_ready = false
					local has_aegis = false
					local wk_reinc = false
					if H.is_real_enemy_hero(u) then
						local uname = NPC.GetUnitName and NPC.GetUnitName(u) or ""
						local has_scepter_u = (uname == "npc_dota_hero_void_spirit") and (NPC.HasScepter and NPC.HasScepter(u)) == true
						local mt = K.MELEE_THREAT_HEROES[uname]
						close_r = K.CLOSE_IN_HEROES[uname] or 0
						local is_saver_hero = K.SAVER_HEROES[uname] == true
						has_aegis = (NPC.HasAegis and NPC.HasAegis(u)) == true
						if mt and mt.ab == nil then
							melee_r = mt.r
						end
						for s_i = 0, 8 do
							local sab = NPC.GetAbilityByIndex(u, s_i)
							if sab and (Ability.GetLevel(sab) or 0) > 0 then
								local scd = Ability.GetCooldown(sab) or 0
								local san = Ability.GetName(sab)
								local sch = (san == "void_spirit_resonant_pulse" and has_scepter_u and Ability.GetCurrentCharges) and (Ability.GetCurrentCharges(sab) or 0) or 0
								if (scd <= 0.6 or sch > 0) and san then
									if K.SETUP_STUNS[san] then has_ss = true end
									if has_scepter_u and san == "void_spirit_resonant_pulse" and (NPC.GetMana(u) or 0) + 25 >= (Ability.GetManaCost(sab) or 0) then
										has_ss = true
									end
									if scd <= 0.5 and K.DANGEROUS_AOE_CASTS[san] then has_nuke = true end
									if mt and mt.ab == san then melee_r = mt.r end
									if is_saver_hero then saver_ready = true end
									if san == "skeleton_king_reincarnation" and (NPC.GetMana(u) or 0) >= (Ability.GetManaCost(sab) or 0) then
										wk_reinc = true
									end
								end
							end
						end
						if not has_ss then
							local hex_it = NPC.GetItem(u, "item_sheepstick", true)
							if hex_it and (Ability.GetCooldown(hex_it) or 0) <= 0.6 then
								has_ss = true
							end
						end
					end
					tr.has_setup_stun = has_ss
					tr.has_ready_nuke = has_nuke
					tr.melee_threat_r = melee_r
					tr.want_close_r = close_r
					tr.is_saver_threat = saver_ready
					tr.has_aegis = has_aegis
					tr.wk_reinc_ready = wk_reinc
				end
				tr.hp_pct = H.hp_pct(u)
				tr.is_casting = is_casting
				tr.cyclone_end = cyclone_end
				tr.hard_disable_end = hard_end
				tr.cc_end = cc_end
				tr.reflect_end = reflect_end
				tr.bkb_end = bkb_end
				tr.is_hex = is_hex
				tr.is_coiled = is_coiled
				tr.coil_end = coil_end
				tr.lotus = lotus
				tr.mirror = mirror
				tr.channel_tp = channel_tp
				tr.channel_spell = channel_spell
				tr.channel_name = channel_name
			end
		end
	end

	for u in pairs(state.enemies) do
		if not seen[u] then
			state.enemies[u] = nil
		end
	end
	for u, rec in pairs(state.reincarnations) do
		if now > (rec.finish_at + 0.65) or not Entity.IsEntity(u) then
			state.reincarnations[u] = nil
		end
	end
end

function H.target_pos(target, tr)
	if target and Entity.IsEntity(target) and not Entity.IsDormant(target) then
		return Entity.GetAbsOrigin(target)
	end
	return tr and tr.pos or nil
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

-- Exact invoker_pro.lua 2-iteration intercept solver for Illusory Orb & projectile items
function H.predict_intercept(me, target, proj_speed, cast_delay, now)
	local my_pos = Entity.GetAbsOrigin(me)
	local tr = state.enemies[target]
	local t_pos = H.target_pos(target, tr)
	if not my_pos or not t_pos then return t_pos, cast_delay end

	local d = H.dist2d(my_pos, t_pos)
	local t = math.min(1.05, cast_delay + d / math.max(1, proj_speed))
	for _ = 1, 2 do
		local p = H.predict_enemy_pos(target, t, now)
		if p then
			d = H.dist2d(my_pos, p)
			t = math.min(1.05, cast_delay + d / math.max(1, proj_speed))
		end
	end

	local p = H.predict_enemy_pos(target, t, now) or t_pos
	local _, _, vlen = H.norm2d(tr and tr.vx or 0, tr and tr.vy or 0)
	local erratic = tr ~= nil and (
		tr.dormant
		or now < (tr.zigzag_until or 0)
		or (not tr.dormant and Entity.IsNPC(target) and NPC.IsTurning(target))
		or vlen > 580
	)
	local max_shift = erratic and 195 or 300
	local shift = H.dist2d(t_pos, p)
	if shift > max_shift then
		local sx, sy = H.norm2d(p.x - t_pos.x, p.y - t_pos.y)
		p = Vector(t_pos.x + sx * max_shift, t_pos.y + sy * max_shift, t_pos.z)
		p = H.clamp_traversable(t_pos, p)
	end
	if erratic and H.dist2d(my_pos, t_pos) >= 160 then
		local ux, uy = H.norm2d(t_pos.x - my_pos.x, t_pos.y - my_pos.y)
		local px, py = H.norm2d(p.x - my_pos.x, p.y - my_pos.y)
		if (ux * px + uy * py) < 0.76 then
			p = Vector(t_pos.x + (p.x - t_pos.x) * 0.45, t_pos.y + (p.y - t_pos.y) * 0.45, t_pos.z)
		end
	end
	p.z = H.ground_z(p.x, p.y, t_pos.z)
	return p, t
end

-- Exact invoker_pro.lua bounded cluster aim (keeps locked target squarely inside AoE)
function H.cluster_aim(me, target, base_pos, aoe_rad, max_shift_ratio)
	if not base_pos or not target then return base_pos end
	if not ui.aoe_cluster:Get() then return base_pos end
	local tp = H.target_pos(target, state.enemies[target])
	if not tp then return base_pos end
	local sr = max_shift_ratio or 0.48
	local best = base_pos
	local best_d = math.huge

	for h, htr in pairs(state.enemies) do
		if h ~= target and htr and htr.alive and not htr.dormant and not htr.invuln and not htr.out_of_game
			and H.is_real_enemy_hero(h) then
			local hp = htr.pos
			if hp then
				local d2 = H.dist2d(base_pos, hp)
				if d2 <= aoe_rad * 1.75 and d2 < best_d then
					local mid = Vector((base_pos.x + hp.x) * 0.5, (base_pos.y + hp.y) * 0.5, base_pos.z)
					if H.dist2d(mid, base_pos) <= aoe_rad * sr and H.dist2d(mid, tp) <= aoe_rad * (sr + 0.12) then
						mid.z = H.ground_z(mid.x, mid.y, base_pos.z)
						best = mid
						best_d = d2
					end
				end
			end
		end
	end
	return best
end

-- ============================================================================
-- Unified Bulletproof Cast Engine (Zero Behavior-Bitmask Drops + Fast Chaining)
-- ============================================================================
function H.needs_stop_to_break_phase()
	if ConVar and type(ConVar.Find) == "function" then
		local cv = ConVar.Find("dota_player_channel_requires_halt")
		if cv and type(ConVar.GetBool) == "function" and ConVar.GetBool(cv) == true then
			return true
		end
	end
	return state.phase_needs_stop == true
end

function H.break_phase_for_cast(me)
	if not me or not H.is_phased(me) then return false end
	local pl = Players.GetLocal()
	if not pl then return false end
	Player.PrepareUnitOrders(pl, Enum.UnitOrder.DOTA_UNIT_ORDER_STOP, nil, Vector(0, 0, 0), nil, Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me, false, false, false, true, K.ORDER_ID, false)
	return true
end

function H.tick_pending_vec_orb(me, now)
	local pv = state.pending_vec_orb
	if not pv then return false end
	if (not pv.ent) or (not Entity.IsAbility(pv.ent)) or now >= pv.expire_at
		or H.is_hard_disabled(me, H.is_phased(me)) or NPC.IsSilenced(me) then
		state.pending_vec_orb = nil
		return false
	end
	local ready = (now >= pv.send_at) or ((now - pv.started_at) >= 0.070 and H.queue_len() == 0)
	if not ready then
		return true
	end
	local pl = Players.GetLocal()
	state.pending_vec_orb = nil
	if pl and pv.cast_pos then
		if H.is_phased(me) and H.needs_stop_to_break_phase() then
			H.break_phase_for_cast(me)
		end
		Player.PrepareUnitOrders(pl, Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION, nil, pv.cast_pos, pv.ent, Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me, false, true, false, false, K.ORDER_ID, false)
		state.last_orb_cast_at = now
		if state.pending_cast and state.pending_cast.id == "orb" then
			state.pending_cast.started_at = now
			state.pending_cast.until_at = now + math.min(0.40, math.max(0.20, H.ping() + 0.18))
		end
	end
	return true
end

function H.cast_order(me, id, target, pos, fast, vec_end)
	local ef = (fast == true)
	local max_q = ef and 7 or 5
	if H.queue_len() >= max_q then return false end
	local ent, def = H.get_action_entity(me, id)
	if not ent or not def then return false end

	local now = H.now()
	local fwd = H.get_forward(me)

	if id ~= "phase" and H.is_phased(me) and H.needs_stop_to_break_phase() then
		H.break_phase_for_cast(me)
	end

	if def.target == "self" then
		Ability.CastTarget(ent, me, false, false, ef, K.ORDER_ID)
		state.item_cast_cd[ent] = now + 0.16
		return true, ent, Entity.GetAbsOrigin(me)
	elseif def.target == "none" then
		Ability.CastNoTarget(ent, false, false, ef, K.ORDER_ID)
		if id == "refresher" then
			state.item_cast_cd = {}
		elseif id == "phase" then
			state.item_cast_cd[ent] = now + 0.18
		elseif id == "jaunt" then
			state.last_jaunt_cast_at = now
			state.item_cast_cd[ent] = now + 0.14
		else
			state.item_cast_cd[ent] = now + 0.16
		end
		return true, ent, Entity.GetAbsOrigin(me)
	elseif def.target == "enemy" then
		if not target or not Entity.IsEntity(target) then return false end
		Ability.CastTarget(ent, target, false, false, ef, K.ORDER_ID)
		state.item_cast_cd[ent] = now + 0.16
		return true, ent, Entity.GetAbsOrigin(target)
	elseif pos then
		-- Safety: if a point-defined item is NO_TARGET in current Dota patch, cast no-target
		if K.ITEMS[id] and H.has_behavior(ent, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_NO_TARGET) then
			Ability.CastNoTarget(ent, false, false, ef, K.ORDER_ID)
			state.item_cast_cd[ent] = now + 0.16
			return true, ent, Entity.GetAbsOrigin(me)
		end

		local cast_pos = H.copy_vec(pos)
		local mp = Entity.GetAbsOrigin(me)
		if id == "blink" then
			local cr = H.get_blink_max_range(me, ent)
			local max_d = math.max(200, cr - 18)
			if mp and H.dist2d(mp, cast_pos) > max_d then
				cast_pos = H.extend2d(mp, cast_pos, max_d, fwd)
			end
		elseif id == "rift" then
			local r_dist = H.get_rift_stats(me, ent)
			local max_d = math.max(100, r_dist - 10)
			if mp and H.dist2d(mp, cast_pos) > max_d then
				cast_pos = H.extend2d(mp, cast_pos, max_d, fwd)
			end
		elseif id == "coil" then
			local c_range = H.get_coil_stats(me, ent)
			local max_d = math.max(200, c_range - 15)
			if mp and H.dist2d(mp, cast_pos) > max_d then
				cast_pos = H.extend2d(mp, cast_pos, max_d, fwd)
			end
		elseif id == "orb" then
			local raw_max = Ability.GetLevelSpecialValueFor(ent, "max_distance") or 0
			if raw_max <= 0 then raw_max = 1950 end
			local max_d = math.min(1350, raw_max - 40)
			if mp and H.dist2d(mp, cast_pos) > max_d then
				cast_pos = H.extend2d(mp, cast_pos, max_d, fwd)
			end
		elseif def.target == "point" then
			local cr = H.spell_cast_range(me, ent, def, id)
			local max_d = math.max(150, cr - 15)
			if mp and cr > 0 and H.dist2d(mp, cast_pos) > max_d then
				cast_pos = H.extend2d(mp, cast_pos, max_d, fwd)
			end
		end

		-- Vector-Target Illusory Orb (Curveball Facet: EF=0 + staggered send matching native client so Humanizer keeps VECTOR_TARGET_POSITION before CAST_POSITION)
		if id == "orb" and H.has_behavior(ent, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_VECTOR_TARGETING) then
			local pl = Players.GetLocal()
			if pl and mp then
				local end_p = vec_end and H.copy_vec(vec_end) or H.extend2d(mp, cast_pos, H.dist2d(mp, cast_pos) + 450, fwd)
				Player.PrepareUnitOrders(pl, Enum.UnitOrder.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION, nil, end_p, ent, Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, me, false, true, false, false, K.ORDER_ID, false)
				state.pending_vec_orb = {
					ent = ent,
					cast_pos = H.copy_vec(cast_pos),
					fast = false,
					started_at = now,
					send_at = now + 0.075,
					expire_at = now + 0.45,
				}
				state.last_orb_cast_at = now
				state.manual_orb_cast_at = 0
				state.manual_orb_dir = nil
				state.last_orb_vec_end = H.copy_vec(end_p)
				state.last_orb_is_curved = (vec_end ~= nil)
				return true, ent, cast_pos
			end
		end

		Ability.CastPosition(ent, cast_pos, false, false, ef, K.ORDER_ID, false)
		if K.ITEMS[id] then
			state.item_cast_cd[ent] = now + 0.16
		end
		if id == "orb" then
			state.last_orb_cast_at = now
			state.manual_orb_cast_at = 0
			state.manual_orb_dir = nil
		elseif id == "coil" then
			state.coil_cast_pos = H.copy_vec(cast_pos)
			state.coil_cast_at = now
		elseif id == "blood_grenade" and target then
			state.grenade_target_cd[target] = now + 1.4
		end
		return true, ent, cast_pos
	end
	return false
end

function H.begin_pending_cast(me, id, ent, target, pos, now, engaged)
	if engaged == true then
		state.combo_engaged = true
	end

	-- Instant NO_TARGET / IMMEDIATE items (Shiva, Veil, Crella's Crozier, BKB, Refresher, etc.) need ZERO pending stall!
	if K.INSTANT_SELF_ITEMS[id] then
		return
	end

	local valid_ent = ent ~= nil and Entity.IsAbility(ent)
	local cd = valid_ent and Ability.GetCooldown(ent) or 0
	local cp = (valid_ent and Ability.GetCastPoint(ent)) or (K.SPELLS[id] and K.SPELLS[id].delay) or 0.02
	local turn_t = 0
	if pos and id ~= "phase" and id ~= "jaunt" then
		turn_t = (NPC.GetTimeToFacePosition and NPC.GetTimeToFacePosition(me, pos)) or 0
	end
	local is_chan = (id == "meteor_hammer" or id == "starforge")
	local is_item_non_chan = (K.ITEMS[id] ~= nil) and (not is_chan) and (id ~= "blink")
	local wait_cap
	if id == "jaunt" then
		wait_cap = math.min(0.18, 0.05 + H.ping())
	elseif id == "phase" then
		wait_cap = math.min(0.28, math.max(0.16, H.ping() + 0.14))
	elseif is_chan then
		wait_cap = 0.65
	elseif is_item_non_chan then
		wait_cap = math.min(0.32, math.max(0.11, cp + turn_t + H.ping() + 0.05))
	else
		wait_cap = math.min(0.38, math.max(0.16, cp + turn_t + H.ping() + 0.06))
	end

	-- Pre-record flight timers immediately for projectile items (even in Free Spells mode where CD stays 0)
	if id == "hex" and target then
		state.hex_flight = { target = target, hex_end = now + 2.8, expire_at = now + 0.35 }
	elseif (id == "eul" or id == "wind_waker") and target and not H.same_entity(target, me) then
		state.eul_flight = { target = target, lift_end = now + 2.5, expire_at = now + 0.35 }
	elseif (id == "atos" or id == "gleipnir") and target then
		state.atos_flight = { target = target, until_at = now + 0.45 }
	elseif id == "ethereal" and target then
		local mp = Entity.GetAbsOrigin(me)
		local tp = (Entity.IsEntity(target) and not Entity.IsDormant(target)) and Entity.GetAbsOrigin(target) or pos
		local d = (mp and tp) and H.dist2d(mp, tp) or 500
		state.eblade_flight = { target = target, impact_at = now + math.min(0.60, (d / 1100.0) + 0.04) }
	end

	if id == "blink" or id == "refresher" or id == "dagon" or id == "ethereal" or id == "coil" or id == "rift" then
		state.sit_cache = nil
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
		is_chan = is_chan,
		saw_channel = false,
		from_phase = H.is_phased(me),
	}
end

-- Returns true if still waiting for an in-flight cast / castpoint / channel
function H.tick_pending_cast(me, now)
	-- Finish 2-tick Curveball Illusory Orb (VECTOR_TARGET_POSITION -> CAST_POSITION) before anything else!
	if H.tick_pending_vec_orb(me, now) then return true end
	-- Check Linken breaker wait first (projectile-aware + ally Linken buff aware + Entity.IsAbility safe)
	if state.pending_linken then
		local pl = state.pending_linken
		local valid_l = pl.ent ~= nil and Entity.IsAbility(pl.ent)
		local sec_l = (valid_l and Ability.SecondsSinceLastUse) and (Ability.SecondsSinceLastUse(pl.ent) or -1) or -1
		local popped = (not valid_l) or (Ability.GetCooldown(pl.ent) > pl.cd + 0.01) or (sec_l >= 0 and sec_l <= 0.30)
		local tgt_linken = false
		if pl.target and Entity.IsEntity(pl.target) and Entity.IsAlive(pl.target) and not Entity.IsDormant(pl.target) then
			tgt_linken = NPC.IsLinkensProtected(pl.target) or NPC.HasModifier(pl.target, "modifier_item_sphere_target")
		end
		local done = false
		if now >= pl.until_at then
			done = true
		elseif pl.is_proj then
			if (popped or (now - pl.started_at) >= 0.12) and not tgt_linken then
				done = true
			end
		else
			if (not tgt_linken) or (popped and now >= ((pl.started_at or now) + H.ping() + 0.04)) then
				done = true
			end
		end
		if done then
			state.pending_linken = nil
		else
			return true
		end
	end

	local pc = state.pending_cast
	if not pc then return false end
	if now < pc.started_at - 0.1 then
		state.pending_cast = nil
		return false
	end

	local ent = pc.ent
	local valid_ent = ent ~= nil and Entity.IsAbility(ent)
	if pc.is_chan then
		if valid_ent and (Ability.IsChannelling(ent) or Ability.IsInAbilityPhase(ent)) then
			pc.saw_channel = true
			return true
		end
		if pc.saw_channel or (not valid_ent) or (Ability.GetCooldown(ent) > pc.cd + 0.01) or now >= pc.until_at then
			state.pending_cast = nil
			return false
		end
		return true
	end

	-- Special completion check for Ethereal Jaunt (no cooldown of its own)
	if pc.id == "jaunt" then
		local mp = Entity.GetAbsOrigin(me)
		local moved = pc.start_pos and mp and H.dist2d(mp, pc.start_pos) > 80
		local deactivated = (not valid_ent) or (not Ability.IsActivated(ent))
		if (not state.orb) or now >= pc.until_at or ((now - pc.started_at) >= 0.04 and (deactivated or moved)) then
			if (not moved) and pc.from_phase and H.is_phased(me) and now >= pc.until_at then
				state.phase_needs_stop = true
				if valid_ent and state.item_cast_cd then state.item_cast_cd[ent] = nil end
				H.break_phase_for_cast(me)
				H.dbg("Phase Shift exit blocked (Channelled Requires Stop on Jaunt) -> auto STOP enabled!")
			end
			if moved or deactivated then
				if moved and state.orb and state.orb.handle then
					state.jaunted_orb_handle = state.orb.handle
				end
				state.orb = nil
				if now < (state.auto_coil_escape_until or 0) then
					state.auto_coil_escape_until = 0
				end
			end
			state.pending_cast = nil
			return false
		end
		return true
	end

	-- Special completion check for Phase Shift: NEVER exit early on CD/SecondsSinceLastUse before modifier_puck_phase_shift arrives (prevents stray MoveTo cancelling Phase Shift!)
	if pc.id == "phase" then
		if H.is_phased(me) or now >= pc.until_at then
			state.pending_cast = nil
			return false
		end
		return true
	end

	-- Special completion check for Blink (also works in Free Spells mode via position jump!)
	local blink_moved = (pc.id == "blink") and pc.start_pos and Entity.GetAbsOrigin(me) and H.dist2d(Entity.GetAbsOrigin(me), pc.start_pos) > 120
	local sec_used = (valid_ent and Ability.SecondsSinceLastUse) and (Ability.SecondsSinceLastUse(ent) or -1) or -1
	local fired = (not valid_ent)
		or (Ability.GetCooldown(ent) > pc.cd + 0.01)
		or (sec_used >= 0 and sec_used <= 0.25 and (now - pc.started_at) >= 0.03)
		or blink_moved
		or ((pc.id == "eul" or pc.id == "wind_waker") and H.same_entity(pc.target, me) and H.is_self_cycloned(me))
		or (pc.id == "orb" and state.orb ~= nil and (now - pc.started_at) >= 0.06)
	if fired then
		if pc.id == "orb" then
			state.last_orb_cast_at = now
			if not state.orb then
				local mp = Entity.GetAbsOrigin(me)
				local orb_speed = (valid_ent and Ability.GetLevelSpecialValueFor(ent, "orb_speed")) or 750
				if orb_speed <= 0 then orb_speed = 750 end
				local orb_max = (valid_ent and Ability.GetLevelSpecialValueFor(ent, "max_distance")) or 1950
				if orb_max <= 0 then orb_max = 1950 end
				local dx, dy = 1, 0
				if mp and pc.pos then
					local nx, ny, nl = H.norm2d(pc.pos.x - mp.x, pc.pos.y - mp.y)
					if nl > 1 then dx, dy = nx, ny end
				else
					local fwd = H.get_forward(me)
					if fwd then dx, dy = fwd.x, fwd.y end
				end
				local is_fj = state.fountain_jaunt ~= nil
				local is_wave_o = (now - (state.wave_clear_orb_thrown_at or 0)) <= 0.85
				local is_combo_orb = (not is_fj) and (not is_wave_o) and ((now - (state.combo_orb_thrown_at or 0)) <= 0.85)
				local is_esc = (not is_fj) and (not is_wave_o) and (not is_combo_orb) and ((now - (state.escape_orb_thrown_at or 0)) <= 0.85)
				local is_vec_o = valid_ent and H.has_behavior(ent, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_VECTOR_TARGETING)
				local is_curved = is_vec_o and (state.last_orb_is_curved == true) and ((now - (state.last_orb_cast_at or 0)) <= 0.85)
				local raw_life = is_curved and (is_fj and 4.95 or 3.60) or (orb_max / orb_speed)
				state.orb = {
					handle = nil,
					origin = mp and H.copy_vec(mp) or nil,
					pos = mp and H.copy_vec(mp) or nil,
					pos_at = now,
					velocity = Vector(dx * orb_speed, dy * orb_speed, 0),
					init_velocity = Vector(dx * orb_speed, dy * orb_speed, 0),
					trail = mp and { H.copy_vec(mp) } or nil,
					curve_end = is_curved and state.last_orb_vec_end and H.copy_vec(state.last_orb_vec_end) or nil,
					is_curveball = is_curved,
					max_dist = orb_max,
					speed = orb_speed,
					cast_time = now,
					max_life = raw_life,
					is_escape = is_esc,
					is_wave_clear = is_wave_o,
					is_combo = is_combo_orb,
					is_fountain_jaunt = is_fj,
				}
			end
		elseif pc.id == "coil" then
			state.coil_cast_at = now
		end
		state.pending_cast = nil
		return false
	end

	if valid_ent and Ability.IsInAbilityPhase(ent) then
		return true
	end

	if now >= pc.until_at then
		-- Auto-detect Dota 2 "Channelled Abilities Require Hold/Stop": if an exit cast from Phase Shift timed out while still phased, enable auto STOP and break Phase Shift now!
		if pc.from_phase and pc.id ~= "phase" and H.is_phased(me) then
			state.phase_needs_stop = true
			if valid_ent and state.item_cast_cd then state.item_cast_cd[ent] = nil end
			H.break_phase_for_cast(me)
			H.dbg("Phase Shift exit blocked (Channelled Requires Stop) -> auto STOP enabled!")
		end
		-- Seed Orb on timeout ONLY if Orb actually launched (Jaunt active or CD jumped) — prevents phantom state.orb when stunned/silenced!
		if pc.id == "orb" and not state.orb then
			local jaunt_ent = H.get_action_entity(me, "jaunt")
			local orb_confirmed = (jaunt_ent ~= nil and Ability.IsActivated(jaunt_ent))
				or (valid_ent and (Ability.GetCooldown(ent) or 0) > (pc.cd or 0) + 0.05)
			if orb_confirmed then
				local mp = Entity.GetAbsOrigin(me)
				local orb_speed = (valid_ent and Ability.GetLevelSpecialValueFor(ent, "orb_speed")) or 750
				if orb_speed <= 0 then orb_speed = 750 end
				local orb_max = (valid_ent and Ability.GetLevelSpecialValueFor(ent, "max_distance")) or 1950
				if orb_max <= 0 then orb_max = 1950 end
				local dx, dy = 1, 0
				if mp and pc.pos then
					local nx, ny, nl = H.norm2d(pc.pos.x - mp.x, pc.pos.y - mp.y)
					if nl > 1 then dx, dy = nx, ny end
				end
				local is_fj = state.fountain_jaunt ~= nil
				local is_wave_o = (now - (state.wave_clear_orb_thrown_at or 0)) <= 0.85
				local is_combo_orb = (not is_fj) and (not is_wave_o) and ((now - (state.combo_orb_thrown_at or 0)) <= 0.85)
				local is_esc = (not is_fj) and (not is_wave_o) and (not is_combo_orb) and ((now - (state.escape_orb_thrown_at or 0)) <= 0.75)
				local is_vec_o = valid_ent and H.has_behavior(ent, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_VECTOR_TARGETING)
				local is_curved = is_vec_o and (state.last_orb_is_curved == true) and ((now - (state.last_orb_cast_at or 0)) <= 0.85)
				local raw_life = is_curved and (is_fj and 4.95 or 3.60) or (orb_max / orb_speed)
				state.orb = {
					handle = nil,
					origin = mp and H.copy_vec(mp) or nil,
					pos = mp and H.copy_vec(mp) or nil,
					pos_at = now,
					velocity = Vector(dx * orb_speed, dy * orb_speed, 0),
					init_velocity = Vector(dx * orb_speed, dy * orb_speed, 0),
					trail = mp and { H.copy_vec(mp) } or nil,
					curve_end = is_curved and state.last_orb_vec_end and H.copy_vec(state.last_orb_vec_end) or nil,
					is_curveball = is_curved,
					max_dist = orb_max,
					speed = orb_speed,
					cast_time = now,
					max_life = raw_life,
					is_escape = is_esc,
					is_wave_clear = is_wave_o,
					is_combo = is_combo_orb,
					is_fountain_jaunt = is_fj,
				}
			end
		end
		state.pending_cast = nil
		return false
	end
	return true
end

-- ============================================================================
-- Shield / Lotus / Linken / Self-Items / Neutral-Saves (invoker_pro.lua exact)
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

function H.is_linken_breaker_enabled(id)
	local d = K.ITEMS[id]
	if d then return ui.linkens:Get(d.menu) end
	return false
end

function H.is_protected_from_linken(id)
	return id == "hex" or id == "bloodthorn" or id == "orchid" or id == "nullifier"
		or id == "ethereal" or id == "dagon" or id == "eul" or id == "wind_waker"
		or id == "abyssal" or id == "skypiercer"
end

function H.pick_linken_breaker(me, target, tr, now, allow_in_phase)
	if not ui.items_enable:Get() or not target then return nil end
	if tr and tr.dormant then return nil end
	local mp = Entity.GetAbsOrigin(me)
	local tp = H.target_pos(target, tr)
	if not mp or not tp then return nil end
	local dist = H.dist2d(mp, tp)
	local t_now = now or H.now()
	local list_l = ui.linkens:ListEnabled() or {}
	for _, menu_name in ipairs(list_l) do
		local id, def = H.find_item_by_menu(menu_name)
		if id and def then
			local ok, ent = H.can_cast_action(me, id, allow_in_phase)
			if ok and ent and not H.shield_blocks_action(me, id, ent, def, target, tr, t_now) then
				local r = H.spell_cast_range(me, ent, def, id)
				if dist <= r + 10 then
					return id
				end
			end
		end
	end
	return nil
end

function H.try_self_items(me, now, allow_in_phase, in_combo, post_phase_trigger)
	if not ui.items_enable:Get() then return false end
	if (not in_combo) and not ui.self_items_outside:Get() then return false end
	local post_phase_fast = (post_phase_trigger == true) or (now <= (state.post_phase_fast_until or 0))
	-- Never trigger defensive items DURING active Phase Shift; pop them instantaneously right after Phase Shift ends
	if (not post_phase_trigger) and (H.is_phased(me) or (state.pending_cast and state.pending_cast.id == "phase" and now < state.pending_cast.until_at)) then return false end
	if (not post_phase_fast) and (now - state.last_self_item_at < 0.12) then return false end
	if H.queue_len() >= (post_phase_fast and 6 or 4) then return false end
	if H.is_hero_channelling(me) or H.is_self_cycloned(me) then return false end
	if (not in_combo) and H.is_stealth_protected(me, now) then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local hp_pct = H.hp_pct(me)
	local nearby = 0
	local closest_d = math.huge
	local enemy_attacking_me = false
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos then
			local hd = H.dist2d(mp, tr.pos)
			if hd <= 950 then
				nearby = nearby + 1
				if hd < closest_d then closest_d = hd end
				if hd <= 750 and (NPC.IsAttacking(h) or (tr.is_casting == true)) then
					enemy_attacking_me = true
				end
			end
		end
	end
	local incoming_threat = (next(state.targeted_projs) ~= nil) or (next(state.phase_casts) ~= nil)
	local silenced_or_rooted = NPC.IsSilenced(me) or H.is_rooted_or_leashed(me)
	if nearby == 0 and not silenced_or_rooted and not incoming_threat then
		return false
	end

	local bkb_hp_thr = ui.bkb_hp:Get()
	local fired_any = false
	for _, menu_name in ipairs(ui.self_items:ListEnabled() or {}) do
		local id = H.find_item_by_menu(menu_name)
		if id and H.is_hud_item_enabled(id, "def") then
			local ok, ent = H.can_cast_action(me, id, post_phase_trigger == true)
			if ok and ent then
				local fire = false
				if id == "bkb" then
					local need_bkb = in_combo
						and (nearby >= ui.bkb_enemies:Get() or hp_pct <= bkb_hp_thr)
						or ((not in_combo) and nearby > 0 and hp_pct <= math.min(40, bkb_hp_thr))
					fire = need_bkb
						and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
						and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
				elseif id == "lotus" then
					fire = (silenced_or_rooted or incoming_threat or ((in_combo or hp_pct <= bkb_hp_thr + 20) and nearby > 0))
						and not NPC.HasModifier(me, "modifier_item_lotus_orb_active")
				elseif id == "blade_mail" then
					fire = (not NPC.HasModifier(me, "modifier_item_blade_mail_reflect"))
						and ((in_combo and nearby > 0 and closest_d <= 850)
							or (nearby > 0 and (enemy_attacking_me or incoming_threat or hp_pct <= bkb_hp_thr + 25)))
				elseif id == "bloodstone" then
					fire = (not NPC.HasModifier(me, "modifier_item_bloodstone_active"))
						and nearby > 0
						and ((in_combo and (hp_pct <= 92 or nearby >= 2 or enemy_attacking_me))
							or ((not in_combo) and hp_pct <= bkb_hp_thr + 15))
				elseif id == "pipe" then
					fire = (not NPC.HasModifier(me, "modifier_item_pipe_barrier"))
						and ((in_combo and nearby > 0 and (closest_d <= 850 or nearby >= 2 or hp_pct <= bkb_hp_thr + 30))
							or (nearby > 0 and (incoming_threat or hp_pct <= bkb_hp_thr + 20)))
				elseif id == "crimson" then
					fire = (not NPC.HasModifier(me, "modifier_item_crimson_guard_extra"))
						and ((in_combo and nearby > 0 and (closest_d <= 850 or nearby >= 2 or hp_pct <= bkb_hp_thr + 30))
							or (nearby > 0 and (enemy_attacking_me or hp_pct <= bkb_hp_thr + 20)))
				elseif id == "glimmer" then
					fire = (not NPC.HasModifier(me, "modifier_item_glimmer_cape_fade"))
						and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVISIBLE)
						and nearby > 0
						and ((in_combo and (closest_d <= 850 or nearby >= 2 or enemy_attacking_me or incoming_threat or hp_pct <= bkb_hp_thr + 25))
							or ((not in_combo) and (hp_pct <= bkb_hp_thr or ((incoming_threat or enemy_attacking_me) and hp_pct <= bkb_hp_thr + 30))))
				elseif id == "ghost" or id == "crellas_crozier" then
					local scepter_shooting = H.is_scepter_coil_live(me, now) and hp_pct > bkb_hp_thr
					local already_eth = NPC.HasModifier(me, "modifier_ghost_state")
						or NPC.HasModifier(me, "modifier_item_ethereal_blade_ethereal")
						or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE)
					fire = (not scepter_shooting) and (not already_eth)
						and nearby > 0
						and ((in_combo and (hp_pct <= bkb_hp_thr + 15 or (enemy_attacking_me and closest_d <= 650)))
							or ((not in_combo) and (hp_pct <= bkb_hp_thr or (enemy_attacking_me and closest_d <= 650 and hp_pct <= bkb_hp_thr + 25))))
				elseif id == "manta" then
					fire = silenced_or_rooted
						or (nearby > 0 and (hp_pct <= bkb_hp_thr or (in_combo and hp_pct <= bkb_hp_thr + 20)))
				elseif id == "solar" then
					fire = in_combo and nearby > 0 and not NPC.HasModifier(me, "modifier_item_solar_crest_armor_addition")
				elseif id == "mjollnir" then
					fire = in_combo and nearby > 0 and not NPC.HasModifier(me, "modifier_item_mjollnir_static")
				end
				if fire then
					local sent, sent_ent = H.cast_order(me, id, me, mp, post_phase_fast)
					if sent then
						H.mark_auto_order_tick()
						state.last_self_item_at = now
						H.begin_pending_cast(me, id, sent_ent, me, mp, now, false)
						H.dbg("Self item: " .. id .. (post_phase_fast and " (post-phase fast)" or ""))
						fired_any = true
						if not (post_phase_fast and K.INSTANT_SELF_ITEMS[id]) then
							return true
						end
					end
				end
			end
		end
	end
	return fired_any
end

function H.try_neutral_saves(me, in_combo, now, allow_in_phase, post_phase_trigger)
	if not ui.neutrals_enable:Get() then return false end
	local post_phase_fast = (post_phase_trigger == true) or (now <= (state.post_phase_fast_until or 0))
	-- Never trigger defensive neutrals DURING active Phase Shift; pop them instantaneously right after Phase Shift ends
	if (not post_phase_trigger) and (H.is_phased(me) or (state.pending_cast and state.pending_cast.id == "phase" and now < state.pending_cast.until_at)) then return false end
	if (not post_phase_fast) and (now - state.last_neutral_save_at < 0.35) then return false end
	if H.queue_len() >= (post_phase_fast and 5 or 3) then return false end
	if H.is_hero_channelling(me) or H.is_hard_disabled(me, post_phase_trigger == true) or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then
		return false
	end
	if (not in_combo) and H.is_stealth_protected(me, now) then return false end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local hp_pct = H.hp_pct(me)
	local mana_pct = H.mp_pct(me)
	local save_hp = ui.neutral_save_hp:Get()

	local nearby = 0
	local closest_enemy, closest_d = nil, math.huge
	local enemy_attacking_me = false
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos then
			local hd = H.dist2d(mp, tr.pos)
			if hd <= 850 then
				nearby = nearby + 1
				if hd < closest_d then
					closest_d = hd
					closest_enemy = h
				end
				if hd <= 650 and NPC.IsAttacking(h) then
					enemy_attacking_me = true
				end
			end
		end
	end

	for _, menu_name in ipairs(ui.neutral_def:ListEnabled() or {}) do
		local id = H.find_item_by_menu(menu_name)
		if id and H.is_hud_item_enabled(id, "neu_def") then
			local ok, ent = H.can_cast_action(me, id, post_phase_trigger == true)
			if ok and ent then
				local fire = false
				local tgt = me
				local pos = mp
				if id == "minotaur_horn" then
					fire = nearby > 0 and (nearby >= ui.bkb_enemies:Get() or hp_pct <= save_hp)
						and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
						and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
				elseif id == "psychic_headband" then
					if closest_enemy and closest_d <= 340 then
						local ctr = state.enemies[closest_enemy]
						local c_safe = ctr and (not ctr.immune and not ctr.invuln and not ctr.out_of_game and not ctr.lotus and not ctr.linken)
						if c_safe and (hp_pct <= save_hp or (closest_d <= 260 and NPC.IsAttacking(closest_enemy))) then
							fire = true
							tgt = closest_enemy
							pos = ctr.pos
						end
					end
				elseif id == "idol_of_screeauk" then
					fire = nearby > 0 and (hp_pct <= save_hp + 20 or enemy_attacking_me)
				elseif id == "ash_legion_shield" then
					fire = nearby > 0 and hp_pct <= save_hp + 25
				elseif id == "metamorphic_mandible" then
					fire = nearby > 0 and hp_pct <= save_hp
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
					local sent, sent_ent = H.cast_order(me, id, tgt, pos, post_phase_fast)
					if sent then
						H.mark_auto_order_tick()
						state.last_neutral_save_at = now
						H.begin_pending_cast(me, id, sent_ent, tgt, pos, now, false)
						return true
					end
				end
			end
		end
	end
	return false
end

-- Live Situational Combat Analyzer: inspects enemy kit, buffs, cluster & kill threshold (0.08s cached)!
function H.analyze_combat_situation(me, target, tr, tp, dist, now)
	local sc = state.sit_cache
	if sc and sc.target == target and now >= sc.at and (now - sc.at) < 0.08 and tr and not tr.dormant then
		sc.sit.is_bkb_active = (tr.immune == true)
		sc.sit.is_channeling = (tr.channel_spell == true or tr.channel_tp == true)
		return sc.sit
	end
	local sit = {
		is_bkb_active = false,
		is_channeling = false,
		has_bkb_or_manta = false,
		has_escape = false,
		has_active_save_buff = false,
		needs_nullifier = false,
		needs_antiheal = false,
		needs_truestrike = false,
		is_carry_threat = false,
		is_clustered = false,
		simple_kill = false,
		can_kill_now = false,
		label = "STANDARD",
	}
	if not target or not tr or tr.dormant then return sit end

	sit.is_bkb_active = (tr.immune == true)
	sit.is_channeling = (NPC.IsChannellingAbility and NPC.IsChannellingAbility(target) == true) or false
	sit.can_kill_now = H.can_magic_kill_now(me, target, tr)

	-- 1. Count nearby enemies around target (cluster AoE detection)
	if tp then
		local cnt = 1
		for h, htr in pairs(state.enemies) do
			if h ~= target and htr.alive and not htr.dormant and not htr.invuln and not htr.out_of_game
				and htr.pos and H.is_real_enemy_hero(h) and H.dist2d(tp, htr.pos) <= 420 then
				cnt = cnt + 1
			end
		end
		sit.is_clustered = (cnt >= 2)
	end

	-- 2. Check active save buffs & evasion modifiers on target
	if H.has_any_mod(target, K.SAVE_BUFF_MODS) then
		sit.has_active_save_buff = true
		sit.needs_nullifier = true
	end
	if H.has_any_mod(target, K.EVASION_MODS) then
		sit.needs_truestrike = true
	end

	-- 3. Check hero archetype (regen/sustain vs right-click carry)
	local uname = NPC.GetUnitName and NPC.GetUnitName(target) or ""
	if K.REGEN_HEROES[uname] then sit.needs_antiheal = true end
	if K.CARRY_HEROES[uname] and dist <= 750 then sit.is_carry_threat = true end
	local hregen = (NPC.GetHealthRegen and NPC.GetHealthRegen(target)) or 0
	if hregen >= 24 or (Entity.GetMaxHealth(target) or 0) >= 2800 then
		sit.needs_antiheal = true
	end

	-- 4. Scan target inventory (0..5) for BKB / Manta / Escapes / Save items / Sustain / Evasion
	for slot = 0, 5 do
		local it = NPC.GetItemByIndex(target, slot)
		if it and Entity.IsAbility(it) then
			local nm = Ability.GetName(it) or ""
			local ready = (Ability.GetCooldown(it) or 0) <= 0.4
			if nm == "item_black_king_bar" or nm == "item_manta" or nm == "item_lotus_orb" then
				if ready then sit.has_bkb_or_manta = true end
			elseif nm == "item_cyclone" or nm == "item_wind_waker" then
				if ready then
					sit.has_bkb_or_manta = true
					sit.needs_nullifier = true
				end
			elseif nm == "item_blink" or nm == "item_swift_blink" or nm == "item_arcane_blink" or nm == "item_overwhelming_blink" then
				if ready then sit.has_escape = true end
			elseif nm == "item_force_staff" or nm == "item_hurricane_pike" or nm == "item_caduceus" or nm:find("caduceus", 1, true) then
				if ready then
					sit.has_escape = true
					sit.needs_nullifier = true
				end
			elseif nm == "item_ghost" or nm == "item_ethereal_blade" or nm == "item_crellas_crozier" or nm:find("crella", 1, true) or nm:find("crozier", 1, true) or nm == "item_glimmer_cape"
				or nm == "item_aeon_disk" or nm == "item_crimson_guard" or nm == "item_solar_crest" or nm == "item_pavise" then
				if ready then sit.needs_nullifier = true end
			elseif nm == "item_satanic" or nm == "item_heart" or nm == "item_bloodstone" then
				sit.needs_antiheal = true
				if nm == "item_satanic" and ready then sit.needs_nullifier = true end
			elseif nm == "item_butterfly" or nm == "item_radiance" or nm == "item_talisman_of_evasion" then
				sit.needs_truestrike = true
			end
		end
	end

	-- 5. Scan target hero abilities (0..5) for ready escape / immunity spells
	for idx = 0, 5 do
		local ab = NPC.GetAbilityByIndex(target, idx)
		if ab and Entity.IsAbility(ab) and (Ability.GetLevel(ab) or 0) > 0 then
			local aname = Ability.GetName(ab) or ""
			if K.ESCAPE_SPELLS[aname] and (Ability.GetCooldown(ab) or 0) <= 0.4 then
				sit.has_escape = true
				if aname == "juggernaut_blade_fury" or aname == "life_stealer_rage" or aname == "slark_dark_pact" or aname == "puck_phase_shift" then
					sit.has_bkb_or_manta = true
				end
				break
			end
		end
	end

	-- 6. Low-HP Execute Check (ONLY skip Refresher Orb on nearly dead <=260 HP target; NEVER skip Dream Coil or Hex!)
	if not sit.is_bkb_active and not sit.is_channeling and not sit.is_clustered then
		local hp = Entity.GetHealth(target) or 0
		if hp > 0 and hp <= 260 and (not sit.has_bkb_or_manta) and (not sit.has_escape) then
			sit.simple_kill = true
		end
	end

	-- Diagnostic situation label
	if sit.is_channeling then sit.label = "CHANNEL"
	elseif sit.is_bkb_active then sit.label = "BKB_ACTIVE"
	elseif sit.has_active_save_buff then sit.label = "DISPEL_SAVE"
	elseif sit.has_bkb_or_manta or sit.has_escape then sit.label = "ANTI_ESCAPE"
	elseif sit.is_clustered then sit.label = "CLUSTER_AOE"
	elseif sit.needs_antiheal then sit.label = "ANTI_HEAL"
	elseif sit.simple_kill then sit.label = "EXECUTE"
	end

	state.sit_cache = { target = target, at = now, sit = sit }
	return sit
end

-- Situational + Priority-Ordered Offensive & Neutral Item Picker
function H.pick_smart_item(me, target, dist, tr, now, pre_spell_only, allow_in_phase, safe_mode, sit)
	if (not ui.items_enable:Get() and not ui.neutrals_enable:Get()) or not target or not tr then return nil end

	local invuln = tr.invuln or false
	local oog = tr.out_of_game or false
	local cc_rem = math.max(0, (tr.cc_end or 0) - now)
	local hard_rem = math.max(0, (tr.hard_disable_end or 0) - now)

	if state.hex_flight and state.hex_flight.target == target and now < state.hex_flight.expire_at then
		local rem = math.max(0, state.hex_flight.hex_end - now)
		cc_rem = math.max(cc_rem, rem)
		hard_rem = math.max(hard_rem, rem)
	end
	local air_rem = math.max(0, (tr.cyclone_end or 0) - now)
	if state.eul_flight and state.eul_flight.target == target and now < state.eul_flight.expire_at then
		air_rem = math.max(air_rem, math.max(0, state.eul_flight.lift_end - now))
	end
	if state.atos_flight and state.atos_flight.target == target and now < state.atos_flight.until_at then
		cc_rem = math.max(cc_rem, (state.atos_flight.until_at - now) + 1.5)
	end

	-- Dream Coil applies a 0.5s initial mini-stun; NEVER let it lock out Hex, Abyssal, Atos, or Gleipnir!
	local coil_ministun = tr.is_coiled and (not tr.is_hex)
		and ((now - (state.coil_cast_at or 0)) <= 1.0)
		and hard_rem <= 0.65
	local eff_hard_rem = coil_ministun and 0 or hard_rem
	local eff_cc_rem = (coil_ministun and not tr.rooted) and 0 or cc_rem

	local has_breaker = (not tr.linken) or (H.pick_linken_breaker(me, target, tr, now, allow_in_phase) ~= nil)
	local has_scepter = NPC.HasScepter(me)
	local scepter_block_eb = (not state.poke_no_coil) and has_scepter and ui.scepter_block_eblade:Get()
	local coil_ready_soon = false
	if scepter_block_eb and ui.combo_abilities:Get(K.SPELLS.coil.menu) then
		local c_ab = H.get_action_entity(me, "coil")
		if c_ab and Ability.GetLevel(c_ab) > 0 and Ability.GetCooldown(c_ab) <= 0.10 then
			coil_ready_soon = true
		end
	end

	if ui.items_enable:Get() then
		local enabled_off = ui.items:ListEnabled() or {}
		local best_id, best_score = nil, -1e9
		local fallback_linken_id = nil
		for idx, menu_name in ipairs(enabled_off) do
			local id, def = H.find_item_by_menu(menu_name)
			if id and def and H.is_hud_item_enabled(id, "off") and id ~= "refresher" and id ~= "blink"
				and not (safe_mode and state.safe_used and state.safe_used[id]) then
				local is_pre_spell = K.PRE_SPELL_ITEMS[id] == true
				if pre_spell_only then
					-- Situational elevation into pre-spell opener pass!
					if sit then
						if id == "vessel" and sit.needs_antiheal then is_pre_spell = true end
						if id == "halberd" and sit.is_carry_threat and eff_hard_rem <= 0.2 then is_pre_spell = true end
						if id == "dagon" and sit.simple_kill then is_pre_spell = true end
						if (id == "eul" or id == "wind_waker") and sit.is_channeling then is_pre_spell = true end
					end
					if is_pre_spell then
						if ui.full_dmg_eblade_first and not ui.full_dmg_eblade_first:Get() then
							if id == "ethereal" or (id == "dagon" and not (sit and sit.simple_kill)) then
								is_pre_spell = false
							end
						else
							if (id == "dagon" and not (sit and sit.simple_kill)) or id == "gleipnir" or id == "atos" then
								is_pre_spell = false
							end
						end
					end
				end
				if (not pre_spell_only) or is_pre_spell then
					local is_ch_hammer = (id == "meteor_hammer" or id == "starforge")
					if (not is_ch_hammer or (not safe_mode and not state.poke_no_coil)) and ((not invuln and not oog) or is_ch_hammer) then
						local ok, ent = H.can_cast_action(me, id, allow_in_phase)
						if ok and ent and not H.shield_blocks_action(me, id, ent, def, target, tr, now)
							and not (def.target == "enemy" and tr.dormant) then
							local r = H.spell_cast_range(me, ent, def, id)
							local max_r
							if def.target == "point" then
								max_r = r + (def.aoe_edge or 0)
							elseif def.target == "none" then
								max_r = r
							else
								max_r = r + 15
							end
							if dist <= max_r then
								local item_ok = true
								local allow_root_in_hex = (id == "atos" or id == "gleipnir") and ui.root_in_hex:Get() and tr.is_hex and hard_rem > 0.20

								if is_ch_hammer then
									if ui.mhammer_ctrl:Get() then
										item_ok = (air_rem >= 1.5 and air_rem <= 2.65) or (not invuln and (hard_rem >= 1.2 or cc_rem >= 1.2 or tr.is_coiled))
									end
								elseif id == "hex" or id == "abyssal" then
									if ui.hex_no_overlap:Get() and (eff_hard_rem > 0.35 or air_rem > 0.20) then
										item_ok = false
									end
								elseif id == "eul" or id == "wind_waker" then
									-- Keep only enemy-facing channel interrupt; self-cyclone is handled by cast_self_cyclone
									if not (sit and sit.is_channeling) then
										item_ok = false
									end
								elseif id == "atos" or id == "gleipnir" then
									if air_rem > 0.25 or ((not state.poke_no_coil) and eff_cc_rem > 0.35 and not allow_root_in_hex) then
										item_ok = false
									end
								elseif id == "orchid" or id == "bloodthorn" then
									local already_sil_item = (not tr.dormant) and (NPC.HasModifier(target, "modifier_bloodthorn_debuff")
										or (id == "orchid" and NPC.HasModifier(target, "modifier_orchid_malevolence_debuff")))
									if air_rem > 0.25 or already_sil_item then
										item_ok = false
									end
								elseif id == "nullifier" then
									if air_rem > 0.25 or ((not tr.dormant) and NPC.HasModifier(target, "modifier_item_nullifier_mute")) then
										item_ok = false
									end
								elseif id == "vessel" or id == "urn" then
									if air_rem > 0.25 or ((not tr.dormant) and (NPC.HasModifier(target, "modifier_item_spirit_vessel_damage") or NPC.HasModifier(target, "modifier_item_urn_damage"))) then
										item_ok = false
									end
								elseif id == "halberd" then
									if air_rem > 0.25 or ((not tr.dormant) and NPC.HasModifier(target, "modifier_heavens_halberd_debuff")) then
										item_ok = false
									end
								elseif id == "dagon" then
									if air_rem > 0.20 or H.is_eblade_in_flight(target, now) then
										item_ok = false
									end
								elseif id == "ethereal" then
									local recent_coil = (now - (state.coil_cast_at or 0)) <= 6.2
									local low_finish = (Entity.GetHealth(target) or 9999) <= 350 and H.can_magic_kill_now(me, target, tr)
									if air_rem > 0.25 or H.is_eblade_in_flight(target, now)
										or ((not tr.dormant) and NPC.HasModifier(target, "modifier_item_ethereal_blade_ethereal")) then
										item_ok = false
									elseif scepter_block_eb and (tr.is_coiled or coil_ready_soon or recent_coil) and not low_finish then
										item_ok = false
									end
								elseif id == "blood_grenade" then
									local bg_deb = (not tr.dormant) and NPC.HasModifier(target, "modifier_item_blood_grenade_debuff")
									local bg_recent = (state.grenade_target_cd[target] or 0) > now
									if air_rem > 0.25 or bg_deb or bg_recent then
										item_ok = false
									end
								elseif id == "shiva" then
									local shiva_gate = math.max(820, r - 30)
									if air_rem > 0.35 or dist > shiva_gate then
										item_ok = false
									end
								elseif id == "veil" then
									local veil_deb = (not tr.dormant) and NPC.HasModifier(target, "modifier_item_veil_of_discord_debuff")
									if air_rem > 0.35 or dist > (r - 15) or veil_deb then
										item_ok = false
									end
								elseif id == "bloodslinger" then
									if air_rem > 0.25 then
										item_ok = false
									end
								end

								if item_ok and tr.linken and def.target == "enemy" and not has_breaker
									and H.is_protected_from_linken(id) and not H.is_linken_breaker_enabled(id) then
									fallback_linken_id = id
									item_ok = false
								end

								if item_ok then
									-- Base score preserves user's drag-and-drop priority; situational modifiers adapt dynamically!
									local score = 1000 - (idx * 12)
									if K.INSTANT_SELF_ITEMS[id] then score = score + 110 end
									if sit then
										if sit.is_channeling then
											if id == "hex" or id == "abyssal" or id == "eul" or id == "wind_waker" then score = score + 820
											elseif id == "atos" or id == "gleipnir" or id == "orchid" or id == "bloodthorn" then score = score + 380 end
										end
										if sit.is_bkb_active then
											if id == "abyssal" then score = score + 800
											elseif id == "nullifier" then score = score + (sit.needs_nullifier and 520 or 200) end
										end
										if sit.has_active_save_buff and id == "nullifier" then
											score = score + 760
										elseif sit.needs_nullifier and id == "nullifier" then
											score = score + 240
										elseif (not sit.needs_nullifier) and id == "nullifier" and pre_spell_only then
											score = score - 220
										end
										if (sit.has_bkb_or_manta or sit.has_escape) and eff_hard_rem <= 0.25 then
											if id == "hex" or id == "abyssal" then
												score = score + 640
											elseif (id == "bloodthorn" or id == "orchid") and not sit.has_bkb_or_manta then
												score = score + 420
											elseif id == "ethereal" or id == "atos" or id == "gleipnir" or id == "vessel" then
												score = score - 180
											end
										end
										if sit.needs_antiheal then
											if id == "shiva" then score = score + 460
											elseif id == "vessel" then score = score + 400 end
										end
										if sit.needs_truestrike and id == "bloodthorn" then
											score = score + 450
										end
										if sit.is_clustered then
											if id == "shiva" or id == "veil" then score = score + 340
											elseif id == "gleipnir" then score = score + 210 end
										end
										if sit.is_carry_threat and eff_hard_rem <= 0.25 and id == "halberd" then
											score = score + 320
										end
										if sit.simple_kill then
											if id == "dagon" then score = score + 460
											elseif id == "hex" or id == "nullifier" or id == "vessel" or id == "halberd" then score = score - 480 end
										end
									end
									if score > best_score then
										best_score = score
										best_id = id
									end
								end
							end
						end
					end
				end
			end
		end
		if best_id then return best_id end
		if fallback_linken_id and not pre_spell_only then
			return fallback_linken_id
		end
	end

	if not pre_spell_only and ui.neutrals_enable:Get() then
		for _, menu_name in ipairs(ui.neutral_off:ListEnabled() or {}) do
			local id, def = H.find_item_by_menu(menu_name)
			if id and def and H.is_hud_item_enabled(id, "neu_off") then
				if id == "fallen_sky" then
					if ((not invuln and not oog) or air_rem > 0.25) and not H.is_rooted_or_leashed(me) then
						local ok, ent = H.can_cast_action(me, id, allow_in_phase)
						if ok and ent and not tr.immune then
							local r = H.spell_cast_range(me, ent, def, id)
							if dist <= r + (def.aoe_edge or 260) then
								local ctrl_ok = (not ui.fallen_sky_ctrl:Get())
									or (air_rem >= 0.45 and air_rem <= 1.25)
									or (not invuln and (hard_rem >= 0.65 or cc_rem >= 0.65 or tr.is_coiled))
								if ctrl_ok then
									return id
								end
							end
						end
					end
				elseif not invuln and not oog then
					local self_buff = (id == "demonicon" or id == "riftshadow_prism" or id == "kobold_cup")
					local ok, ent = H.can_cast_action(me, id, allow_in_phase)
					if ok and ent and (self_buff or not tr.immune) and not (def.target == "enemy" and (tr.lotus or tr.dormant)) then
						local r = H.spell_cast_range(me, ent, def, id)
						local max_r = (def.target == "point") and (r + (def.aoe_edge or 0)) or ((def.target == "none") and r or (r + 5))
						if dist <= max_r then
							local neu_ok = true
							if id == "riftshadow_prism" and H.hp_pct(me) < 25 then
								neu_ok = false
							end
							if neu_ok and tr.linken and def.target == "enemy" and not has_breaker
								and H.is_protected_from_linken(id) and not H.is_linken_breaker_enabled(id) then
								neu_ok = false
							end
							if neu_ok then
								return id
							end
						end
					end
				end
			end
		end
	end

	return nil
end

function H.cast_smart_item(me, id, target, tr, now, fast, allow_in_phase)
	local ent, def = H.get_action_entity(me, id)
	if not ent or not def then return false end
	local mp = Entity.GetAbsOrigin(me)
	local ef = (fast ~= false)

	-- Break Linken's Sphere FIRST if needed (projectile-aware + shield check; falls back cleanly if no dedicated breaker)
	if target and def.target == "enemy" and tr and tr.linken then
		local br_id = H.pick_linken_breaker(me, target, tr, now, allow_in_phase)
		if br_id and br_id ~= id then
			local br_ent = H.get_action_entity(me, br_id)
			local cd_b = (br_ent and Entity.IsAbility(br_ent)) and Ability.GetCooldown(br_ent) or 0
			local br_pos = H.target_pos(target, tr)
			local ok_b = H.cast_order(me, br_id, target, br_pos, ef)
			if ok_b then
				local pspd = K.LINKEN_PROJ_SPEED[br_id]
				local dist_b = (mp and br_pos) and H.dist2d(mp, br_pos) or 600
				local wait_t = pspd and math.min(0.85, (dist_b / pspd) + H.ping() + 0.12) or 0.24
				state.pending_linken = {
					ent = br_ent,
					cd = cd_b,
					target = target,
					is_proj = (pspd ~= nil),
					started_at = now,
					until_at = now + wait_t,
				}
				state.combo_engaged = true
				H.dbg("Linken breaker: " .. br_id)
				return true
			end
		end
	end

	local aim_pos = H.target_pos(target, tr)
	-- Final strict cast-range safety guard so unit-target items NEVER enter pending_cast out of range
	if def.target == "enemy" and mp and aim_pos then
		local r = H.spell_cast_range(me, ent, def, id)
		if r > 0 and H.dist2d(mp, aim_pos) > (r + 18) then
			return false
		end
	end
	if def.target == "point" and target then
		if def.speed then
			aim_pos = H.predict_intercept(me, target, def.speed, def.delay or 0.15, now)
		else
			aim_pos = H.predict_enemy_pos(target, math.min(0.45, def.delay or 0.2), now)
		end
	end

	local sent, sent_ent, used_pos = H.cast_order(me, id, target, aim_pos, ef)
	if sent then
		if K.INSTANT_SELF_ITEMS[id] then
			state.combo_engaged = true
		else
			H.begin_pending_cast(me, id, sent_ent, target, used_pos, now, true)
		end
		H.dbg("Combo item: " .. id)
		return true
	end
	return false
end

-- ============================================================================
-- Multi-Target Optimal AoE Solver (Best Dream Coil)
-- ============================================================================
function H.find_best_aoe_point(center_pos, max_cast_range, aoe_radius, enemies, must_include, pred_dt, now, anchor_pos)
	if not center_pos or #enemies == 0 then return nil end

	local valid_enemies = {}
	local candidates = {}
	local positions = {}
	for i = 1, #enemies do
		local p = (pred_dt and pred_dt > 0 and now) and H.predict_enemy_pos(enemies[i], pred_dt, now) or Entity.GetAbsOrigin(enemies[i])
		if p then
			local idx = #positions + 1
			valid_enemies[idx] = enemies[i]
			positions[idx] = p
			candidates[#candidates + 1] = p
		end
	end
	if #positions == 0 then return nil end
	enemies = valid_enemies

	local r2 = aoe_radius * aoe_radius
	for i = 1, #positions do
		for j = i + 1, #positions do
			local a, b = positions[i], positions[j]
			local dx, dy = b.x - a.x, b.y - a.y
			local d2 = dx * dx + dy * dy
			if d2 > 1 and d2 <= (aoe_radius * 2) * (aoe_radius * 2) then
				local mx, my = (a.x + b.x) * 0.5, (a.y + b.y) * 0.5
				candidates[#candidates + 1] = Vector(mx, my, a.z)
				local d = math.sqrt(d2)
				local h = math.sqrt(math.max(0, r2 - (d * 0.5) * (d * 0.5)))
				if h > 1 then
					local px, py = -dy / d, dx / d
					candidates[#candidates + 1] = Vector(mx + px * h, my + py * h, a.z)
					candidates[#candidates + 1] = Vector(mx - px * h, my - py * h, a.z)
				end
			end
		end
	end

	if #positions >= 3 then
		local sx, sy = 0, 0
		for i = 1, #positions do
			sx = sx + positions[i].x
			sy = sy + positions[i].y
		end
		candidates[#candidates + 1] = Vector(sx / #positions, sy / #positions, positions[1].z)
	end

	local best = nil
	-- Strictly inside real AoE radius so enemies never slip out at the rim during 0.10s castpoint!
	local pad = math.max(120, aoe_radius - 10)
	for c = 1, #candidates do
		local pt = candidates[c]
		local dist_to_me = H.dist2d(center_pos, pt)
		if dist_to_me > max_cast_range then
			pt = H.extend2d(center_pos, pt, max_cast_range)
			dist_to_me = max_cast_range
		end
		local includes_req = (must_include == nil)
		local hits = {}
		local sum_d = 0
		for i = 1, #enemies do
			local d = H.dist2d(pt, positions[i])
			if d <= pad then
				hits[#hits + 1] = enemies[i]
				sum_d = sum_d + d
				if enemies[i] == must_include then includes_req = true end
			end
		end
		if includes_req and #hits > 0 then
			local avg_d = sum_d / #hits
			local cur_d = anchor_pos and H.dist2d(pt, anchor_pos) or 0
			local better = (not best) or (#hits > best.count)
			if (not better) and best and (#hits == best.count) then
				if anchor_pos and math.abs(avg_d - best.avg_d) <= 35 then
					better = cur_d < (best.cur_d or math.huge)
				else
					better = avg_d < best.avg_d
				end
			end
			if better then
				best = {
					pos = Vector(pt.x, pt.y, H.ground_z(pt.x, pt.y, pt.z)),
					count = #hits,
					targets = hits,
					avg_d = avg_d,
					cur_d = cur_d,
					dist = dist_to_me,
				}
			end
		end
	end
	return best
end

-- ============================================================================
-- Bulletproof Live Illusory Orb Tracker (Works Even If source == nil!)
-- ============================================================================
function H.update_orb_tracker(me, now)
	local orb_ab = H.get_action_entity(me, "orb")
	local jaunt = H.get_action_entity(me, "jaunt")
	local mp = Entity.GetAbsOrigin(me)
	local jaunt_active = jaunt ~= nil and Ability.IsActivated(jaunt)
	local is_vec_orb = orb_ab ~= nil and H.has_behavior(orb_ab, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_VECTOR_TARGETING)

	-- Detect manual or freshly launched Illusory Orb via cooldown jump OR manual OnPrepareUnitOrders (works in Free Spells!)
	if orb_ab then
		local o_cd = Ability.GetCooldown(orb_ab) or 0
		local cd_jumped = o_cd > 0.5 and (state.last_orb_cd or 0) <= 0.15
		local manual_win = (state.manual_orb_cast_at or 0) > 0 and (now - state.manual_orb_cast_at) >= 0.08 and (now - state.manual_orb_cast_at) <= 0.40
		local manual_fired = manual_win and (jaunt_active or cd_jumped)
		if (cd_jumped or manual_fired) and not state.orb then
			local orb_speed = Ability.GetLevelSpecialValueFor(orb_ab, "orb_speed") or 750
			if orb_speed <= 0 then orb_speed = 750 end
			local orb_max = Ability.GetLevelSpecialValueFor(orb_ab, "max_distance") or 1950
			if orb_max <= 0 then orb_max = 1950 end
			local dx, dy = 1, 0
			if manual_fired and state.manual_orb_dir then
				dx, dy = state.manual_orb_dir.x, state.manual_orb_dir.y
			else
				local fwd = H.get_forward(me)
				if fwd then dx, dy = fwd.x, fwd.y end
			end
			local is_fj = state.fountain_jaunt ~= nil
			local is_wave_o = (now - (state.wave_clear_orb_thrown_at or 0)) <= 0.85
			local is_combo_orb = (not is_fj) and (not is_wave_o) and ((now - (state.combo_orb_thrown_at or 0)) <= 0.85)
			local is_esc = (not is_fj) and (not is_wave_o) and (not is_combo_orb) and ((now - (state.escape_orb_thrown_at or 0)) <= 0.85)
			local is_script_orb = (now - (state.last_orb_cast_at or 0)) <= 0.65
			local is_manual_orb = (manual_fired or not is_script_orb) and (not is_esc) and (not is_fj) and (not is_combo_orb) and (not is_wave_o)
			local is_curved = is_vec_orb and (state.last_orb_is_curved == true) and ((now - math.max(state.last_orb_cast_at or 0, state.manual_orb_vec_at or 0)) <= 0.85)
			local life_est = is_curved and (is_fj and 4.95 or 3.60) or (orb_max / orb_speed)
			state.orb = {
				handle = nil,
				origin = mp and H.copy_vec(mp) or nil,
				pos = mp and H.copy_vec(mp) or nil,
				pos_at = now,
				velocity = Vector(dx * orb_speed, dy * orb_speed, 0),
				init_velocity = Vector(dx * orb_speed, dy * orb_speed, 0),
				trail = mp and { H.copy_vec(mp) } or nil,
				curve_end = is_curved and state.last_orb_vec_end and H.copy_vec(state.last_orb_vec_end) or nil,
				is_curveball = is_curved,
				max_dist = orb_max,
				speed = orb_speed,
				cast_time = manual_fired and state.manual_orb_cast_at or now,
				max_life = life_est,
				is_escape = is_esc,
				is_wave_clear = is_wave_o,
				is_combo = is_combo_orb,
				is_fountain_jaunt = is_fj,
				is_manual = is_manual_orb,
			}
			state.manual_orb_cast_at = 0
			state.manual_orb_dir = nil
		end
		state.last_orb_cd = o_cd
	end

	-- Sync live handle/position from LinearProjectiles.GetAll() ONLY when an Orb/Jaunt is actually active (saves allocations every idle tick!)
	local all_lp = ((state.orb ~= nil or jaunt_active) and LinearProjectiles and type(LinearProjectiles.GetAll) == "function")
		and LinearProjectiles.GetAll() or nil
	if state.orb then
		local found = false
		if all_lp then
			for i = 1, #all_lp do
				local lp = all_lp[i]
				local match_h = state.orb.handle and lp.handle == state.orb.handle
				local match_src = (not state.orb.handle) and H.same_entity(lp.source, me) and (lp.max_speed or 0) >= 450 and (lp.max_speed or 0) <= 1350
				local match_near = (not state.orb.handle) and (not lp.source) and lp.start_position and state.orb.origin
					and H.dist2d(lp.start_position, state.orb.origin) <= 280
					and (lp.max_speed or 0) >= 500 and (lp.max_speed or 0) <= 1250
				if match_h or match_src or match_near then
					state.orb.handle = lp.handle
					state.orb.origin = lp.start_position or state.orb.origin
					state.orb.pos = lp.position or state.orb.pos
					state.orb.pos_at = now
					if lp.velocity then
						if not state.orb.init_velocity then
							state.orb.init_velocity = H.copy_vec(lp.velocity)
						end
						state.orb.velocity = lp.velocity
					end
					if state.orb.pos then
						state.orb.trail = state.orb.trail or {}
						local tr = state.orb.trail
						local last_pt = tr[#tr]
						if (not last_pt) or H.dist2d(last_pt, state.orb.pos) >= 45 then
							if #tr < 56 then
								tr[#tr + 1] = H.copy_vec(state.orb.pos)
							end
						end
					end
					if lp.max_dist and lp.max_dist > 500 then state.orb.max_dist = lp.max_dist end
					if lp.max_speed and lp.max_speed > 400 then
						state.orb.speed = lp.max_speed
						if not state.orb.is_curveball then
							state.orb.max_life = (state.orb.max_dist or 1950) / lp.max_speed
						end
					end
					found = true
					break
				end
			end
		end
		if state.orb.prt_index and not (state.orb_particles and state.orb_particles[state.orb.prt_index]) then
			state.orb.prt_index = nil
		end
		if (not state.orb.prt_index) and state.orb_particles then
			local best_idx, best_d = nil, 420
			for idx, pt in pairs(state.orb_particles) do
				if (now - (pt.created_t or 0)) <= 0.90 then
					local d = (pt.last_pos and state.orb.origin) and H.dist2d(pt.last_pos, state.orb.origin) or 150
					if d <= best_d then
						best_d = d
						best_idx = idx
					end
				end
			end
			if best_idx then
				state.orb.prt_index = best_idx
				local pt = state.orb_particles[best_idx]
				if (not found) and pt.last_pos and (now - (pt.last_t or 0)) <= 0.16 then
					state.orb.pos = H.copy_vec(pt.last_pos)
					state.orb.pos_at = pt.last_t or now
					state.orb.prt_live = true
				end
			end
		end

		local prt_fresh = state.orb.prt_live == true and ((now - (state.orb.pos_at or 0)) <= 0.22)
		if (not found) and (not prt_fresh) and state.orb.origin and (state.orb.init_velocity or state.orb.velocity) then
			local elapsed = math.max(0, now - state.orb.cast_time)
			state.orb.pos_at = now
			local iv = state.orb.init_velocity or state.orb.velocity
			if state.orb.is_curveball then
				local ivx, ivy, ivl = H.norm2d(iv.x, iv.y)
				if ivl > 10 then
					local spd = state.orb.speed or math.max(600, math.min(900, ivl))
					local init_ang = H.atan2(ivy, ivx)
					local omega = 0
					if state.orb.curve_end then
						local tx = state.orb.curve_end.x - state.orb.origin.x
						local ty = state.orb.curve_end.y - state.orb.origin.y
						local cross = ivx * ty - ivy * tx
						omega = (cross >= 0) and 0.68 or -0.68
					end
					local px, py = state.orb.origin.x, state.orb.origin.y
					local ang = init_ang
					local steps = 6
					local dt_s = elapsed / steps
					for _ = 1, steps do
						ang = ang + omega * (dt_s * 0.5)
						px = px + math.cos(ang) * spd * dt_s
						py = py + math.sin(ang) * spd * dt_s
						ang = ang + omega * (dt_s * 0.5)
					end
					state.orb.pos = Vector(px, py, state.orb.origin.z)
					state.orb.velocity = Vector(math.cos(ang) * spd, math.sin(ang) * spd, 0)
					if state.orb.pos then
						state.orb.trail = state.orb.trail or {}
						local tr = state.orb.trail
						local last_pt = tr[#tr]
						if (not last_pt) or H.dist2d(last_pt, state.orb.pos) >= 35 then
							if #tr < 72 then
								tr[#tr + 1] = H.copy_vec(state.orb.pos)
							end
						end
					end
				end
			else
				state.orb.pos = state.orb.origin + iv:Scaled(elapsed)
			end
		end

		local elapsed = now - state.orb.cast_time
		local max_life = state.orb.max_life or (is_vec_orb and (state.orb.is_fountain_jaunt and 4.95 or 3.60) or 2.6)
		-- Drop tracked Orb cleanly once Ethereal Jaunt deactivates (>=0.45s after launch), never while Jaunt is still active!
		if (elapsed >= 0.45 and jaunt ~= nil and not jaunt_active)
			or (elapsed > (max_life + (state.orb.is_curveball and 1.1 or 0.35)) and not jaunt_active)
			or (elapsed > 0.95 and not jaunt_active and not found and not prt_fresh)
			or elapsed > 5.8 then
			state.orb = nil
		end
	elseif jaunt_active and all_lp then
		for i = 1, #all_lp do
			local lp = all_lp[i]
			local spd = lp.max_speed or (lp.velocity and lp.velocity:Length2D()) or 0
			local owned = H.same_entity(lp.source, me) or ((not lp.source) and lp.start_position and mp and H.dist2d(lp.start_position, mp) <= 950)
			if owned and (not (lp.handle and lp.handle == state.jaunted_orb_handle)) and spd >= 500 and spd <= 1250 then
				local dist = math.max(1000, lp.max_dist or 1950)
				local traveled = lp.start_position and lp.position and H.dist2d(lp.start_position, lp.position) or 0
				local is_fj = state.fountain_jaunt ~= nil
				local is_wave_o = (now - (state.wave_clear_orb_thrown_at or 0)) <= 1.2
				local is_combo_orb = (not is_fj) and (not is_wave_o) and ((now - (state.combo_orb_thrown_at or 0)) <= 1.2)
				local is_esc = (not is_fj) and (not is_wave_o) and (not is_combo_orb) and ((now - (state.escape_orb_thrown_at or 0)) <= 0.85)
				local is_script_orb = (now - (state.last_orb_cast_at or 0)) <= 1.2
				local is_manual_orb = (not is_script_orb) and (not is_esc) and (not is_fj) and (not is_combo_orb) and (not is_wave_o)
				local is_curved = is_vec_orb and (state.last_orb_is_curved == true) and ((now - math.max(state.last_orb_cast_at or 0, state.manual_orb_vec_at or 0)) <= 1.2)
				local rl = is_curved and (is_fj and 4.95 or 3.60) or (dist / spd)
				state.orb = {
					handle = lp.handle,
					origin = lp.start_position or lp.position,
					pos = lp.position,
					pos_at = now,
					velocity = lp.velocity,
					init_velocity = lp.velocity and H.copy_vec(lp.velocity) or nil,
					trail = (lp.start_position or lp.position) and { H.copy_vec(lp.start_position or lp.position) } or nil,
					curve_end = is_curved and state.last_orb_vec_end and H.copy_vec(state.last_orb_vec_end) or nil,
					is_curveball = is_curved,
					max_dist = dist,
					speed = spd,
					cast_time = now - (traveled / spd),
					max_life = rl,
					is_escape = is_esc,
					is_wave_clear = is_wave_o,
					is_combo = is_combo_orb,
					is_fountain_jaunt = is_fj,
					is_manual = is_manual_orb,
				}
				break
			end
		end
	end
end

function H.handle_orb_particle_update(idx, cp, p, now)
	if not idx or not p or not state.orb_particles then return end
	local op = state.orb_particles[idx]
	if not op then return end
	local cpn = (cp == nil) and 0 or cp
	if cpn ~= 0 and cpn ~= 3 then return end
	if math.abs(p.x) < 50 and math.abs(p.y) < 50 then return end

	local orb = state.orb
	if orb and orb.prt_index and orb.prt_index ~= idx then return end

	local ref = (orb and (orb.pos or orb.origin)) or op.last_pos
	if not ref then
		local me = H.get_me()
		ref = me and Entity.GetAbsOrigin(me) or nil
	end
	if ref and H.dist2d(ref, p) > 420 then return end

	if op.cp == nil then
		op.cand = op.cand or {}
		local prev_c = op.cand[cpn]
		if prev_c and H.dist2d(prev_c, p) >= 6 then
			op.cp = cpn
		else
			op.cand[cpn] = H.copy_vec(p)
			if cpn == 0 and (now - (op.created_t or now)) >= 0.04 then
				op.cp = 0
			elseif prev_c == nil and cpn ~= 0 then
				return
			end
		end
	elseif cpn ~= op.cp then
		return
	end

	op.last_pos = H.copy_vec(p)
	op.last_t = now
	if not op.vel_pos then
		op.vel_pos = H.copy_vec(p)
		op.vel_t = now
	end

	if orb then
		orb.prt_index = idx
		orb.prt_live = true
		orb.pos = H.copy_vec(p)
		orb.pos_at = now
		local dt = now - (op.vel_t or now)
		if dt >= 0.022 and op.vel_pos then
			local d = H.dist2d(op.vel_pos, p)
			if d >= 4 and d <= 360 then
				local vx = (p.x - op.vel_pos.x) / dt
				local vy = (p.y - op.vel_pos.y) / dt
				local spd = math.sqrt(vx * vx + vy * vy)
				if spd >= 250 and spd <= 1450 then
					local prev_v = orb.velocity
					if prev_v and op.vel_ready then
						orb.velocity = Vector(prev_v.x * 0.45 + vx * 0.55, prev_v.y * 0.45 + vy * 0.55, 0)
					else
						orb.velocity = Vector(vx, vy, 0)
						op.vel_ready = true
					end
					if (not orb.init_velocity) or (now - (orb.cast_time or now)) <= 0.08 then
						orb.init_velocity = H.copy_vec(orb.velocity)
					end
				end
			end
			op.vel_pos = H.copy_vec(p)
			op.vel_t = now
		end
		orb.trail = orb.trail or {}
		local tr = orb.trail
		local last_pt = tr[#tr]
		if (not last_pt) or H.dist2d(last_pt, p) >= 32 then
			if #tr < 80 then
				tr[#tr + 1] = H.copy_vec(p)
			end
		end
	end
end

function H.orb_remaining_time(now)
	if not state.orb then return 0 end
	return math.max(0, (state.orb.max_life or 2.6) - ((now or H.now()) - state.orb.cast_time))
end

-- ============================================================================
-- Target Selection
-- ============================================================================
function H.select_target(me, combo_active, now)
	local style = ui.target_style:Get() -- 0 = locked, 1 = free
	local radius = ui.target_radius:Get() or 1200
	local mp = Entity.GetAbsOrigin(me)
	local eff_rad = radius
	if H.is_blink_ready(me, true) then
		eff_rad = math.max(eff_rad, 1650)
	end
	local orb_ab = H.get_action_entity(me, "orb")
	if orb_ab and Ability.GetLevel(orb_ab) > 0 and Ability.GetCooldown(orb_ab) <= 0.15 then
		eff_rad = math.max(eff_rad, 1550)
	end
	local coil_ab = H.get_action_entity(me, "coil")
	if (not state.poke_no_coil) and coil_ab and Ability.GetLevel(coil_ab) > 0 and Ability.GetCooldown(coil_ab) <= 0.15 then
		eff_rad = math.max(eff_rad, 1150)
	end

	if combo_active and style == 0 and state.locked_target then
		local l_tr = state.enemies[state.locked_target]
		local lpos = l_tr and H.target_pos(state.locked_target, l_tr) or nil
		local l_max = math.max(eff_rad + 450, 1950)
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
-- Escape & Mobility Engine (Zero Orb Self-Cancellation!)
-- ============================================================================
function H.get_escape_target_pos(me)
	local mp = Entity.GetAbsOrigin(me)
	local mode = ui.escape_dir:Get()
	if mode == 1 then
		return Input.GetWorldCursorPos() or H.get_fountain_pos(me)
	elseif mode == 2 and mp then
		local sx, sy, cnt = 0, 0, 0
		for _, tr in pairs(state.enemies) do
			if tr.alive and not tr.dormant and tr.pos and H.dist2d(mp, tr.pos) <= 1400 then
				sx = sx + (mp.x - tr.pos.x)
				sy = sy + (mp.y - tr.pos.y)
				cnt = cnt + 1
			end
		end
		if cnt > 0 then
			local dx, dy, len = H.norm2d(sx, sy)
			if len > 0.001 then
				return Vector(mp.x + dx * 1500, mp.y + dy * 1500, mp.z)
			end
		end
	end
	return H.get_fountain_pos(me)
end

function H.is_escape_item_enabled(id)
	local d = K.ITEMS[id]
	if not d or not ui.escape_items then return false end
	return ui.escape_items:Get(d.menu) == true
end

function H.has_enemy_setup_stun(me, mp)
	if not mp then return false end
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos and tr.has_setup_stun
			and not tr.stunned and not tr.is_hex and not tr.silenced
			and H.dist2d(mp, tr.pos) <= 1050 then
			return true
		end
	end
	return false
end

function H.cast_self_cyclone(me, mp, now, check_escape_ui, force_eul)
	if (not check_escape_ui) or H.is_escape_item_enabled("wind_waker") then
		local ok_ww, ww = H.can_cast_action(me, "wind_waker", true)
		if ok_ww and ww and H.queue_len() < 6 then
			if H.is_phased(me) and H.needs_stop_to_break_phase() then H.break_phase_for_cast(me) end
			Ability.CastTarget(ww, me, false, false, true, K.ORDER_ID)
			state.item_cast_cd[ww] = now + 0.16
			H.begin_pending_cast(me, "wind_waker", ww, me, mp, now, false)
			return true, "wind_waker"
		end
	end
	if (not check_escape_ui) or H.is_escape_item_enabled("eul") then
		local ok_eul, eul = H.can_cast_action(me, "eul", true)
		if ok_eul and eul and H.queue_len() < 6 then
			-- Anti-Setup Eul Guard: skip stationary self-Eul if nearby enemies have ready setup stuns (unless critical HP <= 25% or forced lethal dodge)
			if (not force_eul) and ui.eul_anti_setup and ui.eul_anti_setup:Get() and H.hp_pct(me) > 25 and H.has_enemy_setup_stun(me, mp) then
				H.dbg_throttled("eul_anti_setup", 0.6, "Anti-Setup Eul Guard: skipped stationary self-Eul (enemy stun/silence setup ready)")
				return false, nil, "blocked_setup"
			end
			if H.is_phased(me) and H.needs_stop_to_break_phase() then H.break_phase_for_cast(me) end
			Ability.CastTarget(eul, me, false, false, true, K.ORDER_ID)
			state.item_cast_cd[eul] = now + 0.16
			H.begin_pending_cast(me, "eul", eul, me, mp, now, false)
			return true, "eul"
		end
	end
	return false, nil
end

function H.has_wind_waker_cyclone(me)
	if NPC.HasModifier(me, "modifier_windwaker")
		or NPC.HasModifier(me, "modifier_wind_waker")
		or NPC.HasModifier(me, "modifier_windwaker_cyclone") then
		return true
	end
	if NPC.HasModifier(me, "modifier_eul_cyclone") and NPC.GetItem(me, "item_wind_waker", true) ~= nil then
		return true
	end
	return false
end

-- Threat & Terrain-Aware Escape Landing Solver (7 angles, avoids enemies/towers/fountain/AoE, rewards cliffs/HG/trees!)
function H.find_best_escape_point(me, mp, esc_pos, max_dist, now)
	if not mp then return esc_pos end
	H.refresh_pos_hazards(me, mp, now)
	local fwd = H.get_forward(me)
	local ex, ey, el = H.norm2d((esc_pos and esc_pos.x or mp.x) - mp.x, (esc_pos and esc_pos.y or mp.y) - mp.y)
	if el < 5 then
		if fwd then
			local fx, fy, fl = H.norm2d(fwd.x, fwd.y)
			if fl > 0.001 then ex, ey = fx, fy else ex, ey = 1, 0 end
		else
			ex, ey = 1, 0
		end
	end

	local angles = { 0, 0.44, -0.44, 0.88, -0.88, 1.38, -1.38 }
	local opts = { use_hg_fog = true, use_triangle = false, anti_cluster = true }
	local best_pt, best_sc = nil, -1e9
	local has_gn = GridNav and type(GridNav.IsTraversable) == "function"

	for i = 1, #angles do
		local a = angles[i]
		local ca, sa = math.cos(a), math.sin(a)
		local dx = ex * ca - ey * sa
		local dy = ex * sa + ey * ca
		local raw = Vector(mp.x + dx * max_dist, mp.y + dy * max_dist, H.ground_z(mp.x + dx * max_dist, mp.y + dy * max_dist, mp.z))
		local cand = H.find_traversable_near(mp, raw, max_dist + 12)
		if cand and H.dist2d(mp, cand) >= math.min(180, max_dist * 0.45) then
			local sc = H.score_position(me, cand, nil, mp, esc_pos, now, opts)
			-- Direction fidelity bonus (respects chosen Fountain / Cursor / Away escape axis)
			sc = sc + math.cos(a) * 260
			-- Cliff / wall / tree-line jump bonus (breaks line-of-sight & ditches melee chasers!)
			if has_gn then
				local mid = Vector((mp.x + cand.x) * 0.5, (mp.y + cand.y) * 0.5, mp.z)
				if not GridNav.IsTraversable(mid) then
					sc = sc + 185
				end
			end
			-- Reward distance gained from closest visible enemy
			local closest_ed = math.huge
			for _, tr in pairs(state.enemies) do
				if tr.alive and not tr.dormant and tr.pos then
					local ed = H.dist2d(cand, tr.pos)
					if ed < closest_ed then closest_ed = ed end
				end
			end
			if closest_ed < math.huge then
				sc = sc + math.min(closest_ed, 1200) * 0.25
			end
			if sc > best_sc then
				best_sc = sc
				best_pt = cand
			end
		end
	end

	return best_pt or H.find_traversable_near(mp, H.extend2d(mp, esc_pos, max_dist, fwd), max_dist + 12)
end

-- Live threat ETA scanner active even while Escape key is held (when Auto Dodge yields to Escape)
function H.escape_imminent_threat_eta(me, mp, now)
	if not mp then return math.huge, false end
	local dt = (state.last_dodge_tick > 0) and H.clamp(now - state.last_dodge_tick, 0, 0.2) or 0.033
	state.last_dodge_tick = now
	if ui.dodge_anim and ui.dodge_anim:Get() then
		H.scan_enemy_casts(me, mp, now)
	end
	local hull = (NPC.GetHullRadius(me) or 24) + 28
	local min_eta = math.huge
	local has_any = false

	for h, pr in pairs(state.targeted_projs) do
		if now > (pr.created_t + 6.0) or (pr.hit_at and (now - pr.hit_at) >= 0.12) or (not pr.hit_at and pr.impact_t and now > (pr.impact_t + 0.15)) then
			state.targeted_projs[h] = nil
		else
			if pr.cur_pos and pr.speed and pr.speed > 0 then
				local rem_d = H.dist2d(pr.cur_pos, mp)
				local step = pr.speed * dt
				if step >= rem_d then
					pr.cur_pos = mp
					if not pr.hit_at then
						pr.hit_at = now
						pr.impact_t = now
					end
				else
					pr.cur_pos = H.extend2d(pr.cur_pos, mp, step)
					pr.impact_t = now + ((rem_d - step) / pr.speed)
				end
			end
			local eta = (pr.impact_t or now) - now
			if eta >= -0.05 and eta <= 1.6 then
				local relevant = (not pr.is_attack)
				if not relevant then
					local src = pr.source
					local src_dmg = (src and Entity.IsNPC(src)) and (NPC.GetTrueMaximumDamage(src) or 80) or 100
					relevant = Entity.GetHealth(me) <= (src_dmg * 1.45)
				end
				if relevant then
					has_any = true
					if eta < min_eta then min_eta = eta end
				end
			end
		end
	end

	for h, lp in pairs(state.linear_projs) do
		if now > (lp.created_t + lp.max_life + 0.3) then
			state.linear_projs[h] = nil
		else
			local cur_pos = lp.live_pos or (lp.origin + lp.dir:Scaled(math.max(0, now - lp.created_t) * lp.speed))
			local rem_dist = lp.dist - H.dist2d(lp.origin, cur_pos)
			if rem_dist > 0 then
				local end_pos = cur_pos + lp.dir:Scaled(rem_dist)
				local perp_d, seg_t = H.point_to_segment_dist2d(mp, cur_pos, end_pos)
				if perp_d <= (lp.radius + hull) then
					local eta = (seg_t * rem_dist) / math.max(1, lp.speed)
					if eta >= -0.04 and eta <= 1.2 then
						has_any = true
						if eta < min_eta then min_eta = eta end
					end
				end
			end
		end
	end

	for _, pc in pairs(state.phase_casts) do
		if pc.unit and Entity.IsAlive(pc.unit) and not Entity.IsDormant(pc.unit) then
			local up = Entity.GetAbsOrigin(pc.unit)
			if up then
				local d = H.dist2d(mp, up)
				local eta = (pc.hit_time or now) - now
				local angle_ok = H.cast_angle_ok(pc.unit, mp, d, pc.dir, pc.min_cos)
				if angle_ok and d <= pc.radius and eta >= -0.05 and eta <= 1.2 then
					has_any = true
					if eta < min_eta then min_eta = eta end
				end
			end
		end
	end

	for idx, at in pairs(state.anim_threats) do
		if now > (at.hit_time + 0.15) or not at.unit or not Entity.IsAlive(at.unit) then
			state.anim_threats[idx] = nil
		elseif not Entity.IsDormant(at.unit) then
			local up = Entity.GetAbsOrigin(at.unit)
			if up then
				local d = H.dist2d(mp, up)
				local eta = (at.hit_time or now) - now
				local angle_ok = H.cast_angle_ok(at.unit, mp, d, at.dir, at.min_cos)
				if angle_ok and d <= at.radius and eta >= -0.04 and eta <= 1.2 then
					has_any = true
					if eta < min_eta then min_eta = eta end
				end
			end
		end
	end

	for k, lp in pairs(state.loc_projs) do
		if now > ((lp.impact_t or 0) + 0.18) then
			state.loc_projs[k] = nil
		elseif lp.target_pos and H.dist2d(mp, lp.target_pos) <= ((lp.radius or 290) + hull) then
			local eta = (lp.impact_t or now) - now
			if eta >= -0.05 and eta <= 1.4 then
				has_any = true
				if eta < min_eta then min_eta = eta end
			end
		end
	end

	for k, di in pairs(state.delayed_impacts) do
		if now > ((di.hit_time or 0) + 0.16) then
			state.delayed_impacts[k] = nil
		else
			if di.follow_unit and Entity.IsEntity(di.follow_unit) and Entity.IsAlive(di.follow_unit) then
				local fp = Entity.GetAbsOrigin(di.follow_unit)
				if fp then di.pos = fp end
			end
			if di.pos and H.dist2d(mp, di.pos) <= ((di.r or 310) + hull) then
				local eta = (di.hit_time or now) - now
				if eta >= -0.05 and eta <= 1.4 then
					has_any = true
					if eta < min_eta then min_eta = eta end
				end
			end
		end
	end

	for k, pd in pairs(state.particle_dodges) do
		if now > ((pd.hit_time or 0) + 0.16) then
			state.particle_dodges[k] = nil
		elseif pd.pos and H.dist2d(mp, pd.pos) <= ((pd.r or 280) + hull) then
			local eta = (pd.hit_time or now) - now
			if eta >= -0.05 and eta <= 1.4 then
				has_any = true
				if eta < min_eta then min_eta = eta end
			end
		end
	end

	for k, md in pairs(state.mod_dodges) do
		if now > ((md.hit_time or 0) + 0.15) or not NPC.HasModifier(me, md.mod_name) then
			state.mod_dodges[k] = nil
		else
			local eta = (md.hit_time or now) - now
			if eta >= -0.05 and eta <= 1.2 then
				has_any = true
				if eta < min_eta then min_eta = eta end
			end
		end
	end

	if H.has_active_shriek_threat(me, mp, now) then
		has_any = true
		if 0.05 < min_eta then min_eta = 0.05 end
	end

	local my_mods = NPC.GetModifiers(me)
	if my_mods then
		for i = 1, #my_mods do
			local m = my_mods[i]
			local mn = Modifier.GetName(m)
			if mn and K.DELAYED_DODGE_MODS[mn] then
				local rem = (Modifier.GetDieTime(m) or 0) - now
				local is_enemy_mod = true
				if mn == "modifier_kunkka_x_marks_the_spot" then
					local caster = Modifier.GetCaster and Modifier.GetCaster(m) or nil
					if caster and Entity.IsSameTeam(me, caster) then is_enemy_mod = false end
				end
				if is_enemy_mod and rem > 0 and rem <= 1.5 then
					has_any = true
					if rem < min_eta then min_eta = rem end
				end
			end
		end
	end

	return min_eta, has_any
end

-- Verifies that Ethereal Jaunt onto state.orb.pos actually improves safety (avoids enemy campers, towers, fountain & ground AoE!)
function H.is_escape_orb_point_safe(me, mp, orb_pos, now)
	if not mp or not orb_pos then return true, false end
	H.refresh_pos_hazards(me, mp, now)
	local my_team = Entity.GetTeamNum(me)
	local enemy_fountain = (my_team == Enum.TeamNum.TEAM_RADIANT) and K.FOUNTAIN_DIRE or K.FOUNTAIN_RADIANT
	if enemy_fountain and H.dist2d(orb_pos, enemy_fountain) <= 1350 then
		return false, false
	end

	local towers = state.pos_towers or {}
	local mp_under_tower, orb_under_tower = false, false
	for i = 1, #towers do
		if H.dist2d(mp, towers[i]) <= 820 then mp_under_tower = true end
		if H.dist2d(orb_pos, towers[i]) <= 820 then orb_under_tower = true end
	end
	if orb_under_tower and not mp_under_tower then
		return false, false
	end

	local hlist = state.hazard_zones_scan or {}
	for i = 1, #hlist do
		if hlist[i].pos and H.dist2d(orb_pos, hlist[i].pos) <= (hlist[i].r + 25) then
			return false, false
		end
	end
	for _, ph in pairs(state.particle_hazards or {}) do
		if ph.pos and now <= (ph.expire_at or 0) and H.dist2d(orb_pos, ph.pos) <= (ph.r + 25) then
			return false, false
		end
	end

	local closest_me, closest_orb = math.huge, math.huge
	for _, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos then
			local dm = H.dist2d(mp, tr.pos)
			local dorb = H.dist2d(orb_pos, tr.pos)
			if dm < closest_me then closest_me = dm end
			if dorb < closest_orb then closest_orb = dorb end
		end
	end
	local safe = (closest_orb >= 360) or (closest_orb > (closest_me + 180))
	local clearly_better = (closest_orb > (closest_me + 240)) or (closest_orb >= 750)
	return safe, clearly_better
end

-- Threat & Terrain-Aware Escape Illusory Orb (avoids enemies/towers/fountain/AoE, favors cliffs/trees!)
function H.cast_smart_escape_orb(me, mp, esc_pos, fwd, now, allow_in_phase, closest_enemy, closest_tp)
	local ok_o, orb_ent = H.can_cast_action(me, "orb", allow_in_phase == true)
	if not ok_o or not orb_ent then return false end
	H.refresh_pos_hazards(me, mp, now)

	local base_pt = H.compute_smart_escape_orb_pos(me, mp, esc_pos, closest_enemy, closest_tp)
	local bx, by, bl = H.norm2d(base_pt.x - mp.x, base_pt.y - mp.y)
	if bl < 1 then
		if fwd then
			local fx, fy, fl = H.norm2d(fwd.x, fwd.y)
			if fl > 0.001 then bx, by = fx, fy else bx, by = 1, 0 end
		else
			bx, by = 1, 0
		end
	end

	local my_team = Entity.GetTeamNum(me)
	local enemy_fountain = (my_team == Enum.TeamNum.TEAM_RADIANT) and K.FOUNTAIN_DIRE or K.FOUNTAIN_RADIANT
	local towers = state.pos_towers or {}
	local has_gn = GridNav and type(GridNav.IsTraversable) == "function"
	local angles = { 0, 0.38, -0.38, 0.78, -0.78, 1.18, -1.18 }
	local best_dx, best_dy = bx, by
	local best_sc = -1e9

	for i = 1, #angles do
		local a = angles[i]
		local ca, sa = math.cos(a), math.sin(a)
		local dx = bx * ca - by * sa
		local dy = bx * sa + by * ca
		local sc = math.cos(a) * 260
		local end_p = Vector(mp.x + dx * 1550, mp.y + dy * 1550, mp.z)
		local mid_p = Vector(mp.x + dx * 700, mp.y + dy * 700, mp.z)

		if enemy_fountain and (H.dist2d(end_p, enemy_fountain) <= 1350 or H.dist2d(mid_p, enemy_fountain) <= 1350) then
			sc = sc - 1500
		end
		for ti = 1, #towers do
			if H.dist2d(end_p, towers[ti]) <= 840 then sc = sc - 720 end
			if H.dist2d(mid_p, towers[ti]) <= 760 then sc = sc - 320 end
		end
		for h, htr in pairs(state.enemies) do
			if htr.alive and not htr.dormant and htr.pos then
				local de = H.dist2d(end_p, htr.pos)
				if de < 650 then sc = sc - (650 - de) * 1.4 end
				local dm = H.dist2d(mid_p, htr.pos)
				if dm < 460 then sc = sc - (460 - dm) * 0.9 end
			end
		end
		-- Cliff / trees flight bonus: Orb flying over impassable terrain is much harder to chase!
		if has_gn and not GridNav.IsTraversable(mid_p) and GridNav.IsTraversable(end_p) then
			sc = sc + 210
		end
		if sc > best_sc then
			best_sc = sc
			best_dx, best_dy = dx, dy
		end
	end

	local cast_pt = Vector(mp.x + best_dx * 1200, mp.y + best_dy * 1200, H.ground_z(mp.x + best_dx * 1200, mp.y + best_dy * 1200, mp.z))
	local sent, sent_ent, used_pos = H.cast_order(me, "orb", nil, cast_pt, true)
	if sent then
		state.escape_orb_thrown_at = now
		state.combo_orb_thrown_at = 0
		state.wave_clear_orb_thrown_at = 0
		H.begin_pending_cast(me, "orb", sent_ent, nil, used_pos, now, false)
		return true
	end
	return false
end

function H.try_escape_fallen_sky(me, mp, esc_pos, fwd, allow_in_phase, now)
	if not H.is_escape_item_enabled("fallen_sky") then return false end
	if H.is_rooted_or_leashed(me) then return false end
	local ok_fs, fs = H.can_cast_action(me, "fallen_sky", allow_in_phase)
	if not ok_fs or not fs then return false end
	local f_range = H.spell_cast_range(me, fs, K.ITEMS.fallen_sky, "fallen_sky") - 25
	if f_range < 400 then f_range = 1175 end
	local fs_pt = H.find_best_escape_point(me, mp, esc_pos, f_range, now)
	local sent, sent_ent, used_pos = H.cast_order(me, "fallen_sky", nil, fs_pt, true)
	if sent then
		state.escape_blinked_at = now
		H.begin_pending_cast(me, "fallen_sky", sent_ent, nil, used_pos, now, false)
		H.dbg("Escape: Threat-Aware Fallen Sky leap!")
		return true
	end
	return false
end

function H.try_escape_dispel(me, mp, near_danger, hp_pct, now)
	for _, mname in ipairs(ui.escape_items:ListEnabled() or {}) do
		local id = H.find_item_by_menu(mname)
		if id then
			if id == "disperser" or id == "lotus" then
				local ok, ent = H.can_cast_action(me, id, false)
				if ok and ent then
					local sent, sent_ent = H.cast_order(me, id, me, mp, true)
					if sent then
						H.begin_pending_cast(me, id, sent_ent, me, mp, now, false)
						H.dbg("Escape: Dispel with " .. id)
						return true
					end
				end
			elseif id == "manta" then
				local ok, ent = H.can_cast_action(me, "manta", false)
				if ok and ent then
					local sent, sent_ent = H.cast_order(me, "manta", nil, mp, true)
					if sent then
						H.begin_pending_cast(me, "manta", sent_ent, me, mp, now, false)
						H.dbg("Escape: Dispel with manta")
						return true
					end
				end
			elseif id == "wind_waker" or id == "eul" then
				local ok, ent = H.can_cast_action(me, id, false)
				if ok and ent and H.queue_len() < 6 then
					Ability.CastTarget(ent, me, false, false, true, K.ORDER_ID)
					state.item_cast_cd[ent] = now + 0.16
					H.begin_pending_cast(me, id, ent, me, mp, now, false)
					H.dbg("Escape: Dispel with " .. id)
					return true
				end
			elseif (id == "bkb" or id == "minotaur_horn")
				and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
				and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE) then
				local ok, ent = H.can_cast_action(me, id, false)
				if ok and ent then
					local sent, sent_ent = H.cast_order(me, id, nil, mp, true)
					if sent then
						H.begin_pending_cast(me, id, sent_ent, me, mp, now, false)
						H.dbg("Escape: Dispel with " .. id)
						return true
					end
				end
			end
		end
	end
	return false
end

function H.is_stealth_protected(me, now)
	local t = now or H.now()
	local stealth = NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVISIBLE)
		or NPC.HasModifier(me, "modifier_item_silver_edge_windwalk")
		or NPC.HasModifier(me, "modifier_item_invisibility_edge_windwalk")
		or NPC.HasModifier(me, "modifier_item_glimmer_cape_fade")
		or ((t - (state.escape_invis_at or 0)) <= 0.75)
	if not stealth then return false end
	local revealed = NPC.HasModifier(me, "modifier_item_dustofappearance")
		or NPC.HasModifier(me, "modifier_truesight")
		or NPC.HasModifier(me, "modifier_slardar_amplify_damage")
		or NPC.HasModifier(me, "modifier_bounty_hunter_track")
		or (next(state.targeted_projs) ~= nil)
	return not revealed
end

-- Core 17 Puck Escape Items (invis_pass=false runs mobility/survival BEFORE Waning Rift; invis_pass=true pops Glimmer/Silver Edge/Shadow Blade AFTER Rift/Orb so nothing breaks invis!)
function H.try_escape_utility_item(me, mp, esc_pos, near_danger, danger_close, closest_enemy, closest_d, hp_pct, allow_in_phase, now, invis_pass, has_threat, has_dot)
	local invis = NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVISIBLE)
	local debuff_imm = NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
	local already_eth = NPC.HasModifier(me, "modifier_ghost_state")
		or NPC.HasModifier(me, "modifier_item_ethereal_blade_ethereal")
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE)
	local incoming = (has_threat == true) or (next(state.targeted_projs) ~= nil) or (next(state.phase_casts) ~= nil)
	local escape_orb_active = (state.orb ~= nil) and (state.orb.is_escape == true)

	for _, mname in ipairs(ui.escape_items:ListEnabled() or {}) do
		local id = H.find_item_by_menu(mname)
		if id and id ~= "fallen_sky" and id ~= "wind_waker" and id ~= "eul" then
			local is_invis_item = (id == "glimmer" or id == "silver_edge" or id == "shadow_blade")
			if (invis_pass and is_invis_item) or ((not invis_pass) and (not is_invis_item)) then
				local ok, ent = H.can_cast_action(me, id, allow_in_phase)
				if ok and ent then
					local fire = false
					local tgt = me
					local pos = mp
					if id == "force_staff" or id == "caduceus" then
						if (not allow_in_phase) and (not H.is_leashed(me)) and H.is_facing_pos(me, esc_pos, 0.35) then
							fire = true
						end
					elseif id == "hurricane_pike" then
						if (not allow_in_phase) and not H.is_leashed(me) then
							local ctr = closest_enemy and state.enemies[closest_enemy] or nil
							if closest_enemy and closest_d <= 450 and ctr
								and not ctr.immune and not ctr.invuln and not ctr.out_of_game and not ctr.lotus and not ctr.linken then
								fire = true
								tgt = closest_enemy
								pos = ctr.pos
							elseif H.is_facing_pos(me, esc_pos, 0.35) then
								fire = true
							end
						end
					elseif id == "disperser" then
						fire = not NPC.HasModifier(me, "modifier_item_disperser_movespeed_buff")
					elseif id == "manta" then
						fire = danger_close or incoming or has_dot or hp_pct <= 75 or (not escape_orb_active)
					elseif id == "lotus" then
						fire = (near_danger or incoming or has_dot or hp_pct <= 85 or (not escape_orb_active))
							and not NPC.HasModifier(me, "modifier_item_lotus_orb_active")
					elseif id == "crellas_crozier" or id == "ghost" or id == "ethereal" then
						fire = (not already_eth) and (near_danger or incoming or hp_pct <= 90 or (not escape_orb_active))
					elseif id == "bkb" or id == "minotaur_horn" then
						fire = (not debuff_imm) and (danger_close or incoming or has_dot or (near_danger and hp_pct <= 80) or hp_pct <= 60)
					elseif id == "glimmer" then
						fire = (not invis) and not NPC.HasModifier(me, "modifier_item_glimmer_cape_fade")
							and ((not escape_orb_active) or (danger_close and hp_pct <= 55) or incoming)
					elseif id == "silver_edge" then
						fire = (not invis) and not NPC.HasModifier(me, "modifier_item_silver_edge_windwalk")
							and not NPC.HasModifier(me, "modifier_item_invisibility_edge_windwalk")
							and ((not escape_orb_active) or (danger_close and hp_pct <= 55) or incoming)
					elseif id == "shadow_blade" then
						fire = (not invis) and not NPC.HasModifier(me, "modifier_item_invisibility_edge_windwalk")
							and not NPC.HasModifier(me, "modifier_item_silver_edge_windwalk")
							and ((not escape_orb_active) or (danger_close and hp_pct <= 55) or incoming)
					end
					if fire then
						local sent, sent_ent = H.cast_order(me, id, tgt, pos, true)
						if sent then
							if is_invis_item then
								state.escape_invis_at = now
							end
							H.begin_pending_cast(me, id, sent_ent, tgt, pos, now, false)
							H.dbg("Escape: Item " .. id)
							return true
						end
					end
				end
			end
		end
	end
	return false
end

function H.run_escape(me, now)
	-- NEVER cancel an in-flight Escape Orb / Blink / Jaunt / Dispel cast!
	if H.tick_pending_cast(me, now) then return true end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local fwd = H.get_forward(me)
	local esc_pos = H.get_escape_target_pos(me)
	local ping = H.ping()
	local phased = H.is_phased(me)
	local phase_rem = phased and H.phase_remaining(me) or 0
	local cycloned = H.is_self_cycloned(me)
	local cyc_rem = cycloned and H.self_cyclone_remaining(me) or 0
	local hp_pct = H.hp_pct(me)
	local invis = NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVISIBLE)
	local rooted_me = H.is_rooted_or_leashed(me)
	local my_team = Entity.GetTeamNum(me)
	local enemy_fountain = (my_team == Enum.TeamNum.TEAM_RADIANT) and K.FOUNTAIN_DIRE or K.FOUNTAIN_RADIANT

	local ok_orb, orb = H.can_cast_action(me, "orb", false)
	local ok_jaunt, jaunt = H.can_cast_action(me, "jaunt", true)
	local ok_phase, phase = H.can_cast_action(me, "phase", false)
	local ok_rift, rift = H.can_cast_action(me, "rift", false)
	local ok_blink, blink = H.can_cast_action(me, "blink", true)
	local ok_ww = H.is_escape_item_enabled("wind_waker") and H.can_cast_action(me, "wind_waker", true)
	local ok_eul = H.is_escape_item_enabled("eul") and H.can_cast_action(me, "eul", true)
	local has_cyclone_ready = ok_ww or ok_eul
	local ok_fs_any = H.is_escape_item_enabled("fallen_sky") and (not rooted_me) and H.can_cast_action(me, "fallen_sky", true)

	local blink_ent = select(1, H.get_action_entity(me, "blink"))
	local blink_cd = blink_ent and (Ability.GetCooldown(blink_ent) or 99) or 99
	local orb_ent_raw = select(1, H.get_action_entity(me, "orb"))
	local orb_cd = orb_ent_raw and (Ability.GetCooldown(orb_ent_raw) or 99) or 99
	local phase_ent_raw = select(1, H.get_action_entity(me, "phase"))
	local phase_cd = phase_ent_raw and (Ability.GetCooldown(phase_ent_raw) or 99) or 99
	local phase_dur = (phase_ent_raw and Ability.GetLevelSpecialValueFor(phase_ent_raw, "duration")) or 1.0
	if phase_dur <= 0 then phase_dur = 1.0 end
	local rift_ent_raw = rift or select(1, H.get_action_entity(me, "rift"))
	local r_dist, r_rad = H.get_rift_stats(me, rift_ent_raw)
	local rift_cd = rift_ent_raw and (Ability.GetCooldown(rift_ent_raw) or 99) or 99

	local orb_rem = H.orb_remaining_time(now)
	local orb_dist = (state.orb and state.orb.pos) and H.dist2d(mp, state.orb.pos) or 0
	local orb_max_d = (state.orb and state.orb.max_dist) or 1950
	-- Distinguish a real Escape Orb from an offensive/manual Orb (so an offensive Orb never blocks Blink/Fallen Sky!)
	local escape_orb_flying = (state.orb ~= nil) and (state.orb.is_escape == true)

	local near_danger = false
	local danger_close = false
	local closest_enemy, closest_tr, closest_d = nil, nil, math.huge
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos then
			local ed = H.dist2d(mp, tr.pos)
			if ed <= 1350 then near_danger = true end
			if ed <= 850 then danger_close = true end
			if ed < closest_d then
				closest_d = ed
				closest_enemy = h
				closest_tr = tr
			end
		end
	end
	local closest_tp = closest_tr and closest_tr.pos or nil
	local has_dot = H.has_any_mod(me, K.DOT_BLINK_MODS)
	local imminent_eta, has_threat = H.escape_imminent_threat_eta(me, mp, now)
	local hit_imminent = imminent_eta <= (0.22 + ping)

	-- 0. While cycloned by Wind Waker / Eul: steer toward scored safe cliff/tree escape point!
	if cycloned then
		if H.has_wind_waker_cyclone(me)
			and cyc_rem > 0.12 and now - state.last_move_at >= 0.10 and H.queue_len() < 2 then
			local glide_pt = H.find_best_escape_point(me, mp, esc_pos, 650, now)
			NPC.MoveTo(me, glide_pt or esc_pos, false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = now
		end
		return true
	end

	-- 0B. STEALTH PROTECTION (Silver Edge / Shadow Blade / Glimmer): NEVER break undetected invisibility!
	if (not phased) and H.is_stealth_protected(me, now) then
		if now - state.last_move_at >= 0.10 and H.queue_len() < 2 then
			NPC.MoveTo(me, esc_pos, false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = now
		end
		return true
	end

	-- 1. INSIDE PHASE SHIFT: Dynamic Exit Planner (Instant Blink -> Safe Max-Range Jaunt -> Fallen Sky -> Smart Early Exit -> 0-Tick Bridge!)
	if phased then
		local blink_ready_in_phase = ui.escape_phase_blink:Get() and (not rooted_me)
			and blink_ent ~= nil and blink_cd > 0.05 and blink_cd <= (phase_rem - 0.10)

		-- 1A. Blink ready right now -> 0-turn Facing Blink under immediate danger/DoT, else Threat-Aware Cliff/Tree Blink!
		if ui.escape_phase_blink:Get() and ok_blink and blink then
			local b_range = H.spell_cast_range(me, blink, K.ITEMS.blink, "blink") - 25
			local blink_pt = nil
			local need_zero_turn = ui.escape_facing_blink:Get() and fwd ~= nil
				and (hit_imminent or has_dot or (danger_close and closest_d <= 550) or has_threat)
			if need_zero_turn then
				local bx, by = mp.x + fwd.x * b_range, mp.y + fwd.y * b_range
				local f_cand = Vector(bx, by, H.ground_z(bx, by, mp.z))
				local into_fountain = enemy_fountain ~= nil and H.dist2d(f_cand, enemy_fountain) <= 1350
				if not into_fountain then
					blink_pt = H.find_traversable_near(mp, f_cand, b_range + 10)
				end
			end
			if not blink_pt then
				blink_pt = H.find_best_escape_point(me, mp, esc_pos, b_range, now)
			end
			local sent, sent_ent, used_pos = H.cast_order(me, "blink", nil, blink_pt, true)
			if sent then
				state.escape_blinked_at = now
				H.begin_pending_cast(me, "blink", sent_ent, nil, used_pos, now, false)
				H.dbg(need_zero_turn and "Escape: Zero-Turn Phase-Shift Blink!" or "Escape: Threat-Aware Phase-Shift Blink!")
				return true
			end
		end

		-- 1B. Flying Orb -> 0-Tick Safe Ethereal Jaunt at max range / Orb expiry / end of Phase Shift
		if ok_jaunt and jaunt and state.orb then
			local wait_for_blink = blink_ready_in_phase and orb_rem > (0.30 + ping)
			if not wait_for_blink then
				local timing_ok = orb_rem <= (0.26 + ping)
					or orb_dist >= (orb_max_d - 180)
					or (phase_rem <= (0.20 + ping) and orb_dist >= 280)
				if timing_ok then
					local orb_safe = (not near_danger and escape_orb_flying) or H.is_escape_orb_point_safe(me, mp, state.orb.pos, now)
					if orb_safe or (hp_pct <= 25 and orb_dist >= 420) then
						local sent, sent_ent = H.cast_order(me, "jaunt", nil, nil, true)
						if sent then
							state.escape_jaunted_at = now
							H.begin_pending_cast(me, "jaunt", sent_ent, nil, nil, now, false)
							H.dbg("Escape: Phase-Shift -> Safe Ethereal Jaunt!")
							return true
						end
					end
				end
			end
		end

		-- 1C. Fallen Sky leap out of Phase Shift when Blink & Orb aren't taking us out
		if ok_fs_any and (not ok_blink) and (not blink_ready_in_phase) and (not escape_orb_flying or phase_rem <= (0.22 + ping)) then
			if H.try_escape_fallen_sky(me, mp, esc_pos, fwd, true, now) then
				return true
			end
		end

		-- 1D. SMART EARLY EXIT: NEVER sit motionless for 3 seconds with NO Orb & NO Blink coming up!
		local orb_ready_in_phase = (not state.orb) and orb_ent_raw ~= nil
			and orb_cd > 0.05 and orb_cd <= (phase_rem - 0.15)
		local dodge_hold = (state.dodge_phase_until or 0) > now or (imminent_eta <= (0.26 + ping))
		if (not state.orb) and (not blink_ready_in_phase) and (not dodge_hold) then
			if H.cast_smart_escape_orb(me, mp, esc_pos, fwd, now, true, closest_enemy, closest_tp) then
				H.dbg("Escape: Early Phase Exit -> Smart Escape Orb!")
				return true
			end
			if ok_ww and (near_danger or has_threat or blink_cd <= 2.7 or orb_cd <= 2.7) then
				local ok_c, cid = H.cast_self_cyclone(me, mp, now, true)
				if ok_c then
					H.dbg("Escape: Early Phase Exit -> Wind Waker Glide!")
					return true
				end
			end
			if not orb_ready_in_phase then
				local ok_r_p, r_p = H.can_cast_action(me, "rift", true)
				if ok_r_p and r_p and not rooted_me and (not invis or (danger_close and hp_pct <= 30)) then
					local jump_pt = H.find_best_escape_point(me, mp, esc_pos, r_dist - 10, now)
					local sent, sent_ent, used_pos = H.cast_order(me, "rift", nil, jump_pt, true)
					if sent then
						H.begin_pending_cast(me, "rift", sent_ent, nil, used_pos, now, false)
						H.dbg("Escape: Early Phase Exit -> Waning Rift!")
						return true
					end
				end
				if H.try_escape_utility_item(me, mp, esc_pos, near_danger, danger_close, closest_enemy, closest_d, hp_pct, true, now, false, has_threat, has_dot) then
					return true
				end
				if H.try_escape_utility_item(me, mp, esc_pos, near_danger, danger_close, closest_enemy, closest_d, hp_pct, true, now, true, has_threat, has_dot) then
					return true
				end
			end
		end

		-- 1E. Seamless 0.00s End-of-Phase Gap Bridge (last 0.14s + ping)
		if phase_rem <= (0.14 + ping) and (not ok_blink) and (not (ok_jaunt and state.orb)) then
			if has_cyclone_ready and (danger_close or has_threat or blink_cd <= 2.7 or orb_cd <= 2.7) then
				local ok_c, cid = H.cast_self_cyclone(me, mp, now, true, false)
				if ok_c then
					H.dbg("Escape: End-of-Phase -> 0-Tick Self " .. tostring(cid))
					return true
				end
			end
			if (not state.orb) and H.cast_smart_escape_orb(me, mp, esc_pos, fwd, now, true, closest_enemy, closest_tp) then
				H.dbg("Escape: End-of-Phase -> Smart Escape Orb!")
				return true
			end
			local ok_r_p, r_p = H.can_cast_action(me, "rift", true)
			if ok_r_p and r_p and not rooted_me then
				local jump_pt = H.find_best_escape_point(me, mp, esc_pos, r_dist - 10, now)
				local sent, sent_ent, used_pos = H.cast_order(me, "rift", nil, jump_pt, true)
				if sent then
					H.begin_pending_cast(me, "rift", sent_ent, nil, used_pos, now, false)
					H.dbg("Escape: End-of-Phase -> Waning Rift Hop!")
					return true
				end
			end
			if H.try_escape_utility_item(me, mp, esc_pos, near_danger, danger_close, closest_enemy, closest_d, hp_pct, true, now, false, has_threat, has_dot) then
				return true
			end
			if H.try_escape_utility_item(me, mp, esc_pos, near_danger, danger_close, closest_enemy, closest_d, hp_pct, true, now, true, has_threat, has_dot) then
				return true
			end
			if has_cyclone_ready then
				local ok_c, cid = H.cast_self_cyclone(me, mp, now, true, true)
				if ok_c then
					H.dbg("Escape: End-of-Phase -> Self " .. tostring(cid))
					return true
				end
			end
		end
		return true
	end

	-- 2. FRAME-0 DISPEL: Clear Silence, Root, or Leash immediately before mobility combos!
	if NPC.IsSilenced(me) or rooted_me then
		if H.try_escape_dispel(me, mp, near_danger, hp_pct, now) then
			return true
		end
	end

	-- 3. BRIEF SETTLE WINDOW (0.35s) right after a clean Blink/Jaunt with no enemies nearby (prevents double-popping on a quick tap, never blocks sustained hold!)
	local just_settled = ((now - (state.escape_blinked_at or 0)) < 0.35) or ((now - (state.escape_jaunted_at or 0)) < 0.35)
	if just_settled and (not near_danger) and (not has_threat) and (not has_dot) and (not state.orb) then
		if now - state.last_move_at >= 0.10 and H.queue_len() < 2 then
			NPC.MoveTo(me, esc_pos, false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = now
		end
		return true
	end

	-- 4. COMBO A — FRAME-0 THREAT-AWARE BLINK / FALLEN SKY (ZERO walking before Blink; never blocked by offensive/manual Orbs!)
	if ok_blink and blink and not escape_orb_flying then
		local b_range = H.spell_cast_range(me, blink, K.ITEMS.blink, "blink") - 25
		local blink_pt = H.find_best_escape_point(me, mp, esc_pos, b_range, now)
		local turn_t = (blink_pt and NPC.GetTimeToFacePosition) and (NPC.GetTimeToFacePosition(me, blink_pt) or 0) or 0
		if hit_imminent and turn_t >= math.max(0.02, imminent_eta - 0.04) then
			if ui.escape_facing_blink:Get() and fwd then
				local bx, by = mp.x + fwd.x * b_range, mp.y + fwd.y * b_range
				local f_pt = Vector(bx, by, H.ground_z(bx, by, mp.z))
				if not (enemy_fountain and H.dist2d(f_pt, enemy_fountain) <= 1350) then
					local safe_f = H.find_traversable_near(mp, f_pt, b_range + 10)
					local sent_f, ent_f, pos_f = H.cast_order(me, "blink", nil, safe_f, true)
					if sent_f then
						state.escape_blinked_at = now
						H.begin_pending_cast(me, "blink", ent_f, nil, pos_f, now, false)
						H.dbg("Escape: Frame-0 Facing Blink (dodging imminent hit)!")
						return true
					end
				end
			end
			if ok_phase and phase then
				local sent_p, ent_p = H.cast_order(me, "phase", nil, nil, true)
				if sent_p then
					H.begin_pending_cast(me, "phase", ent_p, nil, nil, now, false)
					H.dbg("Escape: Imminent Hit -> Phase Shift -> Blink!")
					return true
				end
			end
		end
		local sent, sent_ent, used_pos = H.cast_order(me, "blink", nil, blink_pt, true)
		if sent then
			state.escape_blinked_at = now
			H.begin_pending_cast(me, "blink", sent_ent, nil, used_pos, now, false)
			H.dbg("Escape: Frame-0 Threat-Aware Blink!")
			return true
		end
	end

	if ok_fs_any and (not ok_blink) and (not escape_orb_flying) then
		if H.try_escape_fallen_sky(me, mp, esc_pos, fwd, false, now) then
			return true
		end
	end

	-- 5. FRAME-0 IMMINENT-THREAT DODGE: Dodge lethal / stun / skillshot arriving in <= 0.22s + ping (Phase Shift -> Wind Waker / Eul backup!)
	if hit_imminent then
		if ok_phase and phase then
			local sent, sent_ent = H.cast_order(me, "phase", nil, nil, true)
			if sent then
				H.begin_pending_cast(me, "phase", sent_ent, nil, nil, now, false)
				H.dbg("Escape: Frame-0 Phase Shift Dodge (imminent hit)!")
				return true
			end
		elseif has_cyclone_ready then
			local ok_c, cid = H.cast_self_cyclone(me, mp, now, true, hp_pct <= 30)
			if ok_c then
				H.dbg("Escape: Frame-0 " .. tostring(cid) .. " Dodge (imminent hit)!")
				return true
			end
		end
	end

	-- 6. COMBO B — BLINK DAMAGE-CD RECOVERY BRIDGE (Blink CD <= Phase Shift duration!)
	local blink_recoverable_in_phase = (not rooted_me) and blink_ent ~= nil
		and blink_cd > 0.05 and blink_cd <= (phase_dur - 0.10)
	if blink_recoverable_in_phase and ok_phase and phase and not escape_orb_flying then
		if (not state.orb) and ok_orb and orb and blink_cd >= 1.35 and (imminent_eta > (0.28 + ping)) and hp_pct > 32
			and ((not has_dot) or blink_cd <= (phase_dur - 0.30)) then
			if H.cast_smart_escape_orb(me, mp, esc_pos, fwd, now, false, closest_enemy, closest_tp) then
				H.dbg("Escape: Smart Pre-Phase Orb -> Blink CD Bridge!")
				return true
			end
		elseif near_danger or has_threat or has_dot or hp_pct <= 65 then
			local sent, sent_ent = H.cast_order(me, "phase", nil, nil, true)
			if sent then
				H.begin_pending_cast(me, "phase", sent_ent, nil, nil, now, false)
				H.dbg(string.format("Escape: Phase Shift Blink-CD Bridge (%.1fs)!", blink_cd))
				return true
			end
		end
	end

	-- 7. COMBO C — ANTI-CANCEL WANING RIFT (Melee disabler right in face <= r_rad - 30 -> Silence + Cliff Hop BEFORE Orb/Phase!)
	local melee_unsilenced = closest_enemy ~= nil and closest_tr ~= nil
		and closest_d <= (r_rad - 30)
		and (not closest_tr.stunned) and (not closest_tr.is_hex) and (not closest_tr.silenced) and (not closest_tr.immune)
	if melee_unsilenced and ok_rift and rift and (not rooted_me) and (not escape_orb_flying) and (not invis)
		and hp_pct > 25 and imminent_eta > (0.24 + ping) then
		local jump_pt = H.find_best_escape_point(me, mp, esc_pos, r_dist - 10, now)
		local sent, sent_ent, used_pos = H.cast_order(me, "rift", nil, jump_pt, true)
		if sent then
			H.begin_pending_cast(me, "rift", sent_ent, nil, used_pos, now, false)
			H.dbg("Escape: Anti-Cancel Waning Rift Silence + Cliff Hop!")
			return true
		end
	end

	-- 8. COMBO D — CLASSIC PRO ESCAPE: SMART ORB (FRAME 0) -> IMMEDIATE PHASE SHIFT -> MAX-RANGE SAFE JAUNT!
	if (not state.orb) and ok_orb and orb then
		if H.cast_smart_escape_orb(me, mp, esc_pos, fwd, now, false, closest_enemy, closest_tp) then
			H.dbg("Escape: Frame-0 Smart Threat-Aware Orb!")
			return true
		end
	end

	if state.orb then
		-- 8A. Orb is flying & we are in danger + Phase Shift ready -> IMMEDIATELY Phase Shift so Orb travels safely to max range!
		if ok_phase and phase and orb_rem > (0.35 + ping)
			and (danger_close or has_threat or has_dot or (near_danger and (hp_pct <= 75 or closest_d <= 950))) then
			local sent, sent_ent = H.cast_order(me, "phase", nil, nil, true)
			if sent then
				H.begin_pending_cast(me, "phase", sent_ent, nil, nil, now, false)
				H.dbg("Escape: Orb Flying -> Immediate Phase Shift!")
				return true
			end
		end

		-- 8B. Safe Max-Range Ethereal Jaunt (or panic Jaunt on critical HP when Phase/Blink are down)
		if ok_jaunt and jaunt then
			local critical_panic_jaunt = (not ok_phase) and (not ok_blink) and hp_pct <= 28 and danger_close and orb_dist >= 450
			local max_reach_jaunt = (orb_rem <= (0.28 + ping)) or (orb_dist >= (orb_max_d - 200))
			if max_reach_jaunt or critical_panic_jaunt then
				local orb_safe, orb_better = H.is_escape_orb_point_safe(me, mp, state.orb.pos, now)
				if (not near_danger and escape_orb_flying) or orb_safe or (critical_panic_jaunt and orb_better) then
					local sent, sent_ent = H.cast_order(me, "jaunt", nil, nil, true)
					if sent then
						state.escape_jaunted_at = now
						H.begin_pending_cast(me, "jaunt", sent_ent, nil, nil, now, false)
						H.dbg(critical_panic_jaunt and "Escape: Panic Safe Ethereal Jaunt!" or "Escape: Max-Range Safe Ethereal Jaunt!")
						return true
					end
				end
			end
		end
	end

	-- 9. COMBO E — ESCAPE MOBILITY & SURVIVAL ITEMS (Force Staff, Hurricane Pike, Disperser, Manta, Lotus, Ghost, Ethereal, BKB, Minotaur Horn — NO ok_phase deadlock!)
	if H.try_escape_utility_item(me, mp, esc_pos, near_danger, danger_close, closest_enemy, closest_d, hp_pct, false, now, false, has_threat, has_dot) then
		return true
	end

	-- 10. WANING RIFT CLIFF / TREE ESCAPE HOP (before Wind Waker / Eul & Invis so Rift never breaks your own invisibility!)
	if ok_rift and rift and (not rooted_me) and (not invis or (danger_close and hp_pct <= 30)) then
		local jump_pt = H.find_best_escape_point(me, mp, esc_pos, r_dist - 10, now)
		local sent, sent_ent, used_pos = H.cast_order(me, "rift", nil, jump_pt, true)
		if sent then
			H.begin_pending_cast(me, "rift", sent_ent, nil, used_pos, now, false)
			H.dbg("Escape: Threat-Aware Waning Rift Cliff Hop!")
			return true
		end
	end

	-- 11. COMBO F — WIND WAKER / EUL COOLDOWN BRIDGE & SURVIVAL (Glides over cliffs/trees & ticks 2.5s off Blink / Orb / Phase CD!)
	if has_cyclone_ready and (not ok_blink) and (not ok_fs_any) then
		local bridges_cd = (blink_cd <= 2.7) or (orb_cd <= 2.7) or (phase_cd <= 2.7)
		local ww_orb_bridge = ok_ww and state.orb ~= nil and (not ok_phase) and orb_rem >= 1.15 and (danger_close or has_threat or hp_pct <= 60)
		local ww_escape = ok_ww and (not state.orb) and (not ok_orb)
		local force_turning = (not hit_imminent) and hp_pct > 35 and (not H.is_leashed(me)) and (not H.is_facing_pos(me, esc_pos, 0.35))
			and ((H.is_escape_item_enabled("caduceus") and H.can_cast_action(me, "caduceus", false))
				or (H.is_escape_item_enabled("force_staff") and H.can_cast_action(me, "force_staff", false))
				or (H.is_escape_item_enabled("hurricane_pike") and H.can_cast_action(me, "hurricane_pike", false)))
		local eul_escape = ok_eul and (not force_turning) and (not state.orb) and (not ok_orb) and (not ok_phase)
			and (near_danger or has_threat or has_dot or bridges_cd or hp_pct <= 75)
		if ww_orb_bridge or ww_escape or eul_escape then
			local last_resort = hit_imminent and (hp_pct <= 25)
			local ok_c, cid = H.cast_self_cyclone(me, mp, now, true, last_resort)
			if ok_c then
				H.dbg("Escape: Cooldown Bridge -> Self " .. tostring(cid) .. "!")
				return true
			end
		end
	end

	-- 12. COMBO G — PHASE SHIFT STALL BRIDGE (When Blink & Orb are both on CD, stall for CD recovery or Wind Waker bridge!)
	if ok_phase and phase and (not state.orb) and (near_danger or has_threat or has_dot or hp_pct <= 60) then
		local recovers_tool = (blink_cd <= phase_dur + 0.15) or (orb_cd <= phase_dur + 0.15) or (rift_cd <= phase_dur + 0.15) or has_cyclone_ready
		if recovers_tool or has_threat or danger_close or hp_pct <= 45 then
			local sent, sent_ent = H.cast_order(me, "phase", nil, nil, true)
			if sent then
				H.begin_pending_cast(me, "phase", sent_ent, nil, nil, now, false)
				H.dbg("Escape: Phase Shift Stall / CD Bridge!")
				return true
			end
		end
	end

	-- 13. INVISIBILITY ESCAPE FINISHER (Glimmer Cape / Silver Edge / Shadow Blade — popped AFTER Orb & Rift; Stealth Protection keeps invis unbroken!)
	if H.try_escape_utility_item(me, mp, esc_pos, near_danger, danger_close, closest_enemy, closest_d, hp_pct, false, now, true, has_threat, has_dot) then
		return true
	end

	-- 14. SMOOTH MOVEMENT TOWARD ESCAPE DIRECTION (also aligns facing for Force Staff / Pike)
	if now - state.last_move_at >= 0.10 and H.queue_len() < 2 then
		NPC.MoveTo(me, esc_pos, false, false, false, false, K.ORDER_ID, false)
		state.last_move_at = now
	end
	return true
end
-- ============================================================================
-- Fountain-Jaunt Engine (Zero-Turn Orb -> Instant TP -> Bottle -> Guaranteed Jaunt!)
-- ============================================================================
function H.find_tp_item(me)
	if not me then return nil end
	local mana = NPC.GetMana(me)
	if H.is_hard_disabled(me, false)
		or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED)
		or H.is_rooted_or_leashed(me) then
		return nil
	end

	local function check_tp(it)
		if not it or not Entity.IsAbility(it) then return nil end
		if Ability.IsPassive and Ability.IsPassive(it) then return nil end
		if Item.RequiresCharges and Item.RequiresCharges(it) and (Item.GetCurrentCharges(it) or 0) <= 0 then
			return nil
		end
		if (Ability.GetCooldown(it) or 99) > 0.05 then return nil end
		if mana < (Ability.GetManaCost(it) or 0) then return nil end
		if Ability.IsCastable and not Ability.IsCastable(it, mana) then return nil end
		return it
	end

	-- Modern Dota 2: TP Scroll (and BoT-upgraded TP) lives in dedicated slot 15!
	local tp15 = NPC.GetItemByIndex and NPC.GetItemByIndex(me, 15) or nil
	if check_tp(tp15) then return tp15 end

	local names = { "item_tpscroll", "item_travel_boots_2", "item_travel_boots" }
	for i = 1, #names do
		local it = NPC.GetItem(me, names[i], true)
		if check_tp(it) then return it end
	end
	return nil
end

function H.start_fountain_jaunt(me, now)
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local fpos = H.get_fountain_pos(me)
	if not fpos then return false end
	if NPC.HasModifier(me, "modifier_fountain_aura_buff") or H.dist2d(mp, fpos) <= 950 then
		H.dbg("Fountain-Jaunt: already on fountain")
		return false
	end

	local tp_ent = H.find_tp_item(me)
	if not tp_ent then
		H.dbg("Fountain-Jaunt: no ready TP / Boots of Travel")
		return false
	end

	local jaunt_ab = H.get_action_entity(me, "jaunt")
	local jaunt_active = jaunt_ab ~= nil and Ability.IsActivated(jaunt_ab)

	-- If an Orb is already flying with enough time left (>= 3.2s for 3.0s TP + refill), go straight into TP!
	if state.orb and H.orb_remaining_time(now) >= 3.2 then
		state.orb.is_fountain_jaunt = true
		state.fountain_jaunt = {
			stage = "tp",
			started_at = now,
			orb_cast_at = state.orb.cast_time or now,
			orb_max_life = state.orb.max_life or (state.orb.is_curveball and 4.95 or 3.55),
			orb_cd_before = 0,
			start_pos = H.copy_vec(mp),
			start_dist_f = H.dist2d(mp, fpos),
			tp_sent_at = 0,
			tp_started_at = 0,
			chan_ended_at = 0,
			on_fountain_at = 0,
			bottle_sipped_at = 0,
			jaunt_sent_at = 0,
			orb_is_curved = state.orb.is_curveball == true,
		}
		H.dbg("Fountain-Jaunt: reusing flying Orb -> TP to fountain!")
		return true
	end

	local ok_orb, orb = H.can_cast_action(me, "orb", false)
	if not ok_orb or not orb then
		H.dbg("Fountain-Jaunt: Illusory Orb not ready")
		return false
	end

	local is_vec = H.has_behavior(orb, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_VECTOR_TARGETING)
	local orb_max = Ability.GetLevelSpecialValueFor(orb, "max_distance") or 1950
	if orb_max <= 0 then orb_max = 1950 end
	local orb_spd = Ability.GetLevelSpecialValueFor(orb, "orb_speed") or 750
	if orb_spd <= 0 then orb_spd = 750 end

	-- Throw Illusory Orb STRICTLY TOWARD OUR FOUNTAIN!
	local dx, dy, dl = H.norm2d(fpos.x - mp.x, fpos.y - mp.y)
	if dl < 1 then dx, dy = 1, 0 end

	local cast_pos, vec_end
	local curve_ang = 0
	if is_vec then
		-- Curveball: throw toward fountain (~1250u) + wide 126° arc vector (950u -> ~768u sideways, ~559u back) for clear curved flight & long Jaunt window
		local aim_d = math.min(1250, math.max(900, orb_max - 200))
		cast_pos = Vector(mp.x + dx * aim_d, mp.y + dy * aim_d, H.ground_z(mp.x + dx * aim_d, mp.y + dy * aim_d, mp.z))
		curve_ang = 2.20
		local ca, sa = math.cos(curve_ang), math.sin(curve_ang)
		local rx, ry = dx * ca - dy * sa, dx * sa + dy * ca
		vec_end = Vector(cast_pos.x + rx * 950, cast_pos.y + ry * 950, cast_pos.z)
	else
		-- Standard Illusory Orb: full max range straight toward fountain!
		local aim_d = math.max(950, orb_max - 40)
		cast_pos = Vector(mp.x + dx * aim_d, mp.y + dy * aim_d, H.ground_z(mp.x + dx * aim_d, mp.y + dy * aim_d, mp.z))
		vec_end = nil
	end

	state.fountain_jaunt = {
		stage = "orb",
		started_at = now,
		orb_cast_at = 0,
		orb_max_life = is_vec and 4.95 or (orb_max / orb_spd),
		orb_cd_before = Ability.GetCooldown(orb) or 0,
		start_pos = H.copy_vec(mp),
		start_dist_f = H.dist2d(mp, fpos),
		tp_sent_at = 0,
		tp_started_at = 0,
		chan_ended_at = 0,
		on_fountain_at = 0,
		bottle_sipped_at = 0,
		jaunt_sent_at = 0,
		orb_is_curved = is_vec,
	}

	local sent, sent_ent, used_pos = H.cast_order(me, "orb", nil, cast_pos, true, vec_end)
	if sent then
		H.begin_pending_cast(me, "orb", sent_ent, nil, used_pos, now, false)
		local raw_behav = (orb and Entity.IsAbility(orb) and Ability and type(Ability.GetBehavior) == "function")
			and Ability.GetBehavior(orb) or nil
		local behav_str = (raw_behav ~= nil) and tostring(raw_behav) or "nil"
		local cp_log = used_pos or cast_pos
		if is_vec and vec_end then
			H.dbg(string.format("Fountain-Jaunt: is_vec=true behav=%s ang=%.2f cast=(%.0f,%.0f) vec=(%.0f,%.0f)",
				behav_str, curve_ang, cp_log.x, cp_log.y, vec_end.x, vec_end.y))
		else
			H.dbg(string.format("Fountain-Jaunt: is_vec=false behav=%s cast=(%.0f,%.0f) vec=nil",
				behav_str, cp_log.x, cp_log.y))
		end
		return true
	end

	state.fountain_jaunt = nil
	return false
end

function H.run_fountain_jaunt(me, now)
	local fj = state.fountain_jaunt
	if not fj then return false end

	local mp = Entity.GetAbsOrigin(me)
	local fpos = H.get_fountain_pos(me)
	if not mp or not fpos then
		state.fountain_jaunt = nil
		return false
	end

	-- Safety timeout
	if (now - fj.started_at) > 7.5 then
		state.fountain_jaunt = nil
		return false
	end

	local orb_ab = H.get_action_entity(me, "orb")
	local jaunt_ab = H.get_action_entity(me, "jaunt")
	local jaunt_active = jaunt_ab ~= nil and Ability.IsActivated(jaunt_ab)
	local orb_launched = (state.orb ~= nil)
		or jaunt_active
		or (orb_ab ~= nil and (Ability.GetCooldown(orb_ab) or 0) > (fj.orb_cd_before or 0) + 0.05)

	-- Keep Fountain-Jaunt's own Orb clock synced to live state.orb so cross-map PVS drops never cause early Jaunt!
	if state.orb then
		state.orb.is_fountain_jaunt = true
		if fj.orb_is_curved and not state.orb.is_curveball then
			state.orb.is_curveball = true
			state.orb.max_life = math.max(state.orb.max_life or 0, 4.95)
		end
		if state.orb.cast_time and state.orb.cast_time > 0 then
			fj.orb_cast_at = state.orb.cast_time
		end
		if state.orb.max_life and state.orb.max_life > 0 then
			fj.orb_max_life = state.orb.max_life
		end
	end

	-- Stage 1: Finish Orb cast animation with ZERO wasted frames -> immediately start TP!
	if fj.stage == "orb" then
		if orb_launched then
			state.pending_cast = nil
			if state.orb then
				state.orb.is_fountain_jaunt = true
				fj.orb_cast_at = state.orb.cast_time or now
				fj.orb_max_life = state.orb.max_life or fj.orb_max_life
			elseif (fj.orb_cast_at or 0) <= 0 then
				fj.orb_cast_at = now
			end
			fj.stage = "tp"
		elseif H.tick_pending_cast(me, now) then
			return true
		elseif (now - fj.started_at) >= 0.45 then
			if state.orb then
				state.orb.is_fountain_jaunt = true
				fj.orb_cast_at = state.orb.cast_time or now
				fj.orb_max_life = state.orb.max_life or fj.orb_max_life
			elseif (fj.orb_cast_at or 0) <= 0 then
				fj.orb_cast_at = now
			end
			fj.stage = "tp"
		else
			return true
		end
	end

	-- NEVER abort while Ethereal Jaunt is still active (even if LinearProjectiles dropped state.orb across the map!)
	if fj.stage ~= "orb" and (not state.orb) and (not jaunt_active) and (now - fj.started_at) >= 0.65 then
		H.dbg("Fountain-Jaunt: Orb expired before return")
		state.fountain_jaunt = nil
		return false
	end

	local is_tping = H.is_hero_channelling(me) or NPC.HasModifier(me, "modifier_teleporting")
	local dist_f = H.dist2d(mp, fpos)
	local has_f_aura = NPC.HasModifier(me, "modifier_fountain_aura_buff")
	local tp_jumped = fj.start_pos ~= nil and H.dist2d(mp, fj.start_pos) >= 650 and dist_f < ((fj.start_dist_f or dist_f) - 450)
	local on_fountain = has_f_aura or (dist_f <= 1150) or tp_jumped

	-- Stage 2: Cast TP Scroll / Boots of Travel to Fountain (NEVER skip to refill before TP was actually sent!)
	if fj.stage == "tp" then
		if is_tping then
			fj.stage = "channeling"
			fj.tp_started_at = now
			fj.chan_ended_at = 0
			return true
		elseif fj.tp_sent_at > 0 and on_fountain then
			fj.stage = "refill"
			fj.on_fountain_at = now
		elseif (now - fj.tp_sent_at) >= 0.16 then
			local tp_ent = H.find_tp_item(me)
			if not tp_ent then
				if (now - fj.started_at) >= 1.20 then
					state.fountain_jaunt = nil
					return false
				end
				return true
			end
			local _, f_vis = Render.WorldToScreen(fpos)
			Ability.CastPosition(tp_ent, fpos, false, false, true, K.ORDER_ID, not f_vis)
			fj.tp_sent_at = now
			H.dbg("Fountain-Jaunt: casting TP to fountain!")
			return true
		else
			return true
		end
	end

	-- Stage 3: Channeling TP to Fountain (NEVER cancel TP & detect arrival immediately on teleport completion!)
	if fj.stage == "channeling" then
		if (not is_tping) and on_fountain then
			fj.stage = "refill"
			fj.on_fountain_at = now
		elseif is_tping then
			fj.chan_ended_at = 0
			return true
		else
			if fj.chan_ended_at == 0 then
				fj.chan_ended_at = now
			end
			if on_fountain then
				fj.stage = "refill"
				fj.on_fountain_at = now
			elseif (now - fj.chan_ended_at) >= 0.35 then
				H.dbg("Fountain-Jaunt: TP cancelled, aborting")
				state.fountain_jaunt = nil
				return false
			else
				return true
			end
		end
	end

	-- Stage 4: On Fountain -> sip Bottle -> GUARANTEED Ethereal Jaunt snap back!
	if fj.stage == "refill" then
		-- Done once we snapped off the fountain or Jaunt was consumed!
		if fj.jaunt_sent_at > 0 and ((not on_fountain) or (not jaunt_active and not state.orb)) then
			state.fountain_jaunt = nil
			return false
		end

		-- Compute true Orb remaining time using live state.orb OR Fountain-Jaunt's own saved Orb clock (never panic-jaunt early on PVS drop!)
		local orb_rem
		if state.orb then
			orb_rem = H.orb_remaining_time(now)
		elseif (fj.orb_cast_at or 0) > 0 then
			orb_rem = math.max(0, (fj.orb_cast_at + (fj.orb_max_life or (fj.orb_is_curved and 4.95 or 3.55))) - now)
		else
			orb_rem = 0
		end
		local lead = 0.22 + H.ping()
		local hp = H.hp_pct(me)
		local mpp = H.mp_pct(me)

		-- Sip Bottle while healing on fountain (fountain aura refills charge back to 3/3 immediately for max regen!)
		local bot = NPC.GetItem(me, "item_bottle", true)
		local bot_charges = (bot and Item.GetCurrentCharges) and (Item.GetCurrentCharges(bot) or 0) or 3
		if bot and Item.IsItemEnabled(bot) and bot_charges > 0 and (Ability.GetCooldown(bot) or 99) <= 0.05
			and (hp < 98 or mpp < 98) and not NPC.HasModifier(me, "modifier_bottle_regeneration")
			and (now - fj.bottle_sipped_at) >= 0.35 and orb_rem > (lead + 0.15) then
			Ability.CastNoTarget(bot, false, false, true, K.ORDER_ID)
			fj.bottle_sipped_at = now
		end

		-- ALWAYS stay on fountain until the VERY END of the Orb (0.22s + ping before expiry) -> casts Ethereal Jaunt right at the end!
		local must_jaunt_now = (orb_rem <= lead)

		if must_jaunt_now then
			local ok_fj_j, fj_j_ent = H.can_cast_action(me, "jaunt", true)
			if ok_fj_j and fj_j_ent then
				if fj.jaunt_sent_at == 0 or (now - fj.jaunt_sent_at) >= 0.06 then
					Ability.CastNoTarget(fj_j_ent, false, false, true, K.ORDER_ID)
					fj.jaunt_sent_at = now
					H.dbg(string.format("Fountain-Jaunt: Casting Ethereal Jaunt! (rem=%.2fs aura=%s HP=%d%% MP=%d%%)", orb_rem, tostring(has_f_aura), hp, mpp))
				end
				return true
			elseif (not jaunt_active) and (not state.orb) then
				state.fountain_jaunt = nil
				return false
			end
		end
		return true
	end

	return false
end

-- ============================================================================
-- Orbwalk / Hit & Run / Kiting (Exact Invoker Pro Attack-Launch Sync!)
-- ============================================================================
function H.get_combo_keep_dist(me)
	local atk_r = (NPC.GetAttackRange(me) or 550) + (NPC.GetAttackRangeBonus(me) or 0)
	local hr_on = (ui.hitrun and ui.hitrun:Get() == true)
	local keep_pct = (ui.keep_distance and ui.keep_distance:Get()) or 65
	local keep_on = hr_on and keep_pct > 0
	local eff_keep = math.min(atk_r - 25, atk_r * (keep_pct / 100.0))
	local kite_on = hr_on and (ui.kiting and ui.kiting:Get() == true)
	return atk_r, eff_keep, kite_on, keep_on
end

function H.move_step(me, target, tr, now, force_kite)
	if H.queue_len() >= 2 then return end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return end
	if not target then
		if ui.no_target_mode:Get() == 0 and now - state.last_move_at >= 0.14 then
			local cp = Input.GetWorldCursorPos()
			if cp and (not state.last_move_pos or H.dist2d(cp, state.last_move_pos) > 30 or now - state.last_move_at >= 0.40) then
				NPC.MoveTo(me, cp, false, false, false, false, K.ORDER_ID, false)
				state.last_move_at = now
				state.last_move_pos = H.copy_vec(cp)
			end
		end
		return
	end

	local ms = ui.move_style:Get() -- 0=To Target, 1=To Cursor, 2=Stand Still
	if ms == 2 and not force_kite then return end
	local tp = H.target_pos(target, tr)
	local atk_r, eff_keep, kite_on, keep_on = H.get_combo_keep_dist(me)
	if force_kite then kite_on = true end

	-- 1. True Hit -> Step Away -> Hit -> Step Away Kiting (stays strictly in attack range while Dream Coil holds target!)
	if tp and kite_on then
		local d = H.dist2d(mp, tp)
		local target_coiled = (tr and tr.is_coiled == true)
			or ((state.coil_cast_at or 0) > 0 and (now - state.coil_cast_at) <= 5.6 and state.coil_cast_pos and H.dist2d(state.coil_cast_pos, tp) <= 640)
		local exit_hp = ui.elusive_exit_hp:Get() or 25
		local coil_leash = target_coiled and (exit_hp <= 0 or H.hp_pct(me) > exit_hp)
		local kite_max_d = coil_leash and math.max(380, atk_r - 105) or (atk_r + 65)
		local chase_min_d = coil_leash and math.max(430, atk_r - 15) or (atk_r + 95)

		if d <= kite_max_d then
			if now - state.last_move_at < 0.09 then return end
			local ax, ay = H.norm2d(mp.x - tp.x, mp.y - tp.y)
			if math.abs(ax) < 0.01 and math.abs(ay) < 0.01 then ax, ay = 1, 0 end
			local nx, ny = ax, ay
			-- In Move to Cursor mode, let player steer kite angle as long as cursor isn't walking straight into enemy
			if ms == 1 then
				local cp = Input.GetWorldCursorPos()
				if cp then
					local cx, cy, cl = H.norm2d(cp.x - mp.x, cp.y - mp.y)
					if cl > 45 and (cx * ax + cy * ay) > 0.15 then
						nx, ny = cx, cy
					end
				end
			end
			local step_d
			if coil_leash then
				-- Step back only to comfortable ~atk_r - 45 combat ring so Puck NEVER runs far away from coiled target!
				local target_ring = math.max(410, atk_r - 45)
				step_d = H.clamp((target_ring - d) + 35, 90, 210)
			else
				step_d = H.clamp(250 + math.max(0, atk_r - d) * 0.35, 250, 370)
			end
			local away = H.clamp_traversable(mp, Vector(mp.x + nx * step_d, mp.y + ny * step_d, mp.z))
			if H.dist2d(mp, away) < 70 then
				local c45, s45 = 0.70710678, 0.70710678
				local a1 = H.clamp_traversable(mp, Vector(mp.x + (nx * c45 - ny * s45) * step_d, mp.y + (nx * s45 + ny * c45) * step_d, mp.z))
				local a2 = H.clamp_traversable(mp, Vector(mp.x + (nx * c45 + ny * s45) * step_d, mp.y + (-nx * s45 + ny * c45) * step_d, mp.z))
				away = (H.dist2d(a1, tp) >= H.dist2d(a2, tp)) and a1 or a2
			end
			away = H.steer_wheel_move_pos(mp, away, now)
			NPC.MoveTo(me, away, false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = now
			state.last_move_pos = H.copy_vec(away)
			return
		end
		-- Enemy ran outside attack range (or beyond Coil combat ring): step cleanly back into attack edge!
		if ms == 0 and d > chase_min_d and now - state.last_move_at >= 0.12 then
			local nx, ny = H.norm2d(mp.x - tp.x, mp.y - tp.y)
			local edge_r = math.max(120, atk_r - 65)
			local dst = (math.abs(nx) >= 0.01 or math.abs(ny) >= 0.01)
				and H.clamp_traversable(mp, Vector(tp.x + nx * edge_r, tp.y + ny * edge_r, tp.z))
				or tp
			dst = H.steer_wheel_move_pos(mp, dst, now)
			NPC.MoveTo(me, dst, false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = now
			state.last_move_pos = H.copy_vec(dst)
			return
		end
		if ms == 0 then return end
	end

	-- 2. Move to Cursor style
	if ms == 1 then
		if now - state.last_move_at < 0.14 then return end
		local cp = Input.GetWorldCursorPos()
		if cp and (not state.last_move_pos or H.dist2d(cp, state.last_move_pos) > 30 or now - state.last_move_at >= 0.40) then
			local mv_cp = H.steer_wheel_move_pos(mp, cp, now)
			NPC.MoveTo(me, mv_cp, false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = now
			state.last_move_pos = H.copy_vec(mv_cp)
		end
		return
	end

	-- 3. Move to Target (honors Keep Distance % ring + Adaptive Threat Spacing!)
	if not tp then return end
	local stop_r = keep_on and math.min(atk_r - 25, math.max(eff_keep, 100)) or math.min(atk_r - 35, 510)
	if ui.pos_threat_spacing and ui.pos_threat_spacing:Get() then
		stop_r = H.get_adaptive_spacing(me, target, tr, tp, stop_r, atk_r - 20)
	end
	local d = H.dist2d(mp, tp)
	if keep_on and eff_keep > 90 and d < (eff_keep - 35) and now - state.last_move_at >= 0.12 then
		local ax, ay = H.norm2d(mp.x - tp.x, mp.y - tp.y)
		if math.abs(ax) < 0.01 and math.abs(ay) < 0.01 then ax, ay = 1, 0 end
		local away = H.steer_wheel_move_pos(mp, H.clamp_traversable(mp, Vector(tp.x + ax * stop_r, tp.y + ay * stop_r, tp.z)), now)
		NPC.MoveTo(me, away, false, false, false, false, K.ORDER_ID, false)
		state.last_move_at = now
		state.last_move_pos = H.copy_vec(away)
		return
	end
	local chase_r = math.max(stop_r + 20, atk_r - 20)
	if d > chase_r and now - state.last_move_at >= 0.14 then
		local dst = tp
		if stop_r > 60 then
			local nx, ny = H.norm2d(mp.x - tp.x, mp.y - tp.y)
			if math.abs(nx) >= 0.01 or math.abs(ny) >= 0.01 then
				dst = H.clamp_traversable(mp, Vector(tp.x + nx * stop_r, tp.y + ny * stop_r, tp.z))
			end
		end
		dst = H.steer_wheel_move_pos(mp, dst, now)
		NPC.MoveTo(me, dst, false, false, false, false, K.ORDER_ID, false)
		state.last_move_at = now
		state.last_move_pos = H.copy_vec(dst)
	end
end

function H.try_attack_or_move(me, target, tr, now, break_phase, force_kite)
	if H.is_hero_channelling(me) or state.pending_cast then return end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return end
	local force_break = (break_phase == true) and H.is_phased(me)

	if not target or not tr or not tr.pos then
		if force_break then
			if (now - state.last_move_at) >= 0.08 and H.queue_len() < 5 then
				if H.needs_stop_to_break_phase() then H.break_phase_for_cast(me) end
				local dst = Input.GetWorldCursorPos() or mp
				NPC.MoveTo(me, dst, false, false, false, true, K.ORDER_ID, false)
				state.last_move_at = now
			end
			return
		end
		H.move_step(me, nil, nil, now, force_kite)
		return
	end

	local tp = H.target_pos(target, tr)
	if not tp then return end
	local d = H.dist2d(mp, tp)
	local atk_r = H.get_combo_keep_dist(me)

	-- Invulnerable / cycloned target: move/kite cleanly while waiting for landing!
	if tr.invuln or tr.out_of_game or NPC.HasState(target, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then
		if force_break then
			if (now - state.last_move_at) >= 0.08 and H.queue_len() < 5 then
				if H.needs_stop_to_break_phase() then H.break_phase_for_cast(me) end
				NPC.MoveTo(me, (ui.move_style:Get() == 1 and Input.GetWorldCursorPos()) or tp, false, false, false, true, K.ORDER_ID, false)
				state.last_move_at = now
			end
			return
		end
		H.move_step(me, target, tr, now, force_kite)
		return
	end

	-- Strict OnProjectile-Synced Hit & Run + True Hit-and-Kite (ZERO cancelled attack swings!)
	if ui.attack_in_combo:Get() and not tr.dormant and not tr.nightmared
		and (state.wheel_block_attack_until or 0) <= now
		and not NPC.HasState(target, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE)
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DISARMED) then
		local chase_atk_r = (ui.move_style:Get() == 0) and (atk_r + 200) or (atk_r + 45)
		if d <= chase_atk_r then
			local max_q = force_break and 5 or 2
			if H.queue_len() >= max_q then return end
			local pl = Players.GetLocal()
			local atk_cd = (NPC.GetSecondsPerAttack and NPC.GetSecondsPerAttack(me, false)) or 0.85
			local since_launch = now - (state.last_atk_launch_at or 0)
			local since_cmd = now - (state.last_attack_at or 0)
			local target_changed = (state.last_atk_target ~= target)
			local attacking_now = (NPC.IsAttacking(me) == true)

			if force_break then
				if pl and since_cmd >= 0.08 then
					if H.needs_stop_to_break_phase() then H.break_phase_for_cast(me) end
					Player.AttackTarget(pl, me, target, false, false, true, K.ORDER_ID, false)
					state.last_attack_at = now
					state.last_atk_target = target
					return
				end
			elseif ui.hitrun:Get() or force_kite then
				local atk_pt = H.clamp(atk_cd * 0.28, 0.14, 0.32)
				local ready = since_launch >= math.max(0.16, atk_cd - atk_pt)
				local atk_pending = (state.last_attack_at or 0) > (state.last_atk_launch_at or 0)
				local swing_wait = H.clamp(atk_cd * 0.60 + 0.35, 0.55, 1.35)

				-- RULE #1: NEVER move/kite while an attack swing is pending or hero is mid-animation!
				-- Wait strictly for real projectile launch in script.OnProjectile!
				if atk_pending and (not target_changed) then
					if attacking_now then
						return
					end
					if since_cmd < swing_wait then
						return
					end
				end

				-- RULE #2: Attack cooldown ready -> issue AttackTarget and wait for projectile launch!
				if ready and pl and (not attacking_now or target_changed or since_cmd >= swing_wait) and since_cmd >= 0.14 then
					Player.AttackTarget(pl, me, target, false, false, false, K.ORDER_ID, false)
					state.last_attack_at = now
					state.last_atk_target = target
					return
				end

				-- RULE #3: Projectile JUST launched (not atk_pending) and attack is on cooldown (not ready) -> INSTANT backswing cancel & kite away!
				if (not ready) and (not atk_pending) and since_launch >= 0.02 then
					H.move_step(me, target, tr, now, force_kite)
					return
				end
				return
			else
				if pl and (not attacking_now or target_changed) and since_cmd >= 0.22 then
					Player.AttackTarget(pl, me, target, false, false, false, K.ORDER_ID, false)
					state.last_attack_at = now
					state.last_atk_target = target
					return
				end
				return
			end
		end
	end

	-- Guaranteed Phase Shift break order if nothing else broke Phase Shift
	if force_break then
		if (now - state.last_move_at) >= 0.08 and (now - state.last_attack_at) >= 0.08 and H.queue_len() < 5 then
			if H.needs_stop_to_break_phase() then H.break_phase_for_cast(me) end
			local dst = (ui.move_style:Get() == 1 and Input.GetWorldCursorPos()) or tp
			NPC.MoveTo(me, dst, false, false, false, true, K.ORDER_ID, false)
			state.last_move_at = now
		end
		return
	end

	H.move_step(me, target, tr, now, force_kite)
end

function H.control_units(me, target, now)
	if not ui.unit_control:Get() or not ui.unit_attack:Get() or not target then return end
	if now - (state.last_unit_order_at or 0) < 0.30 or H.queue_len() >= 2 then return end
	local tr = state.enemies[target]
	if not tr or tr.dormant or tr.invuln or tr.out_of_game or tr.nightmared then return end
	local pl = Players.GetLocal()
	if not pl then return end
	local allow_illus = ui.unit_types:Get("Illusions")
	local allow_summons = ui.unit_types:Get("Summons")
	if not allow_illus and not allow_summons then return end

	local my_team = Entity.GetTeamNum(me)
	local ordered = false
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if u and not H.same_entity(u, me) and Entity.IsAlive(u) and not Entity.IsDormant(u)
			and Entity.GetTeamNum(u) == my_team and not NPC.IsStructure(u) and not NPC.IsCourier(u) then
			local owner = Entity.GetOwner(u) or (Entity.RecursiveGetOwner and Entity.RecursiveGetOwner(u))
			if H.same_entity(owner, me) or H.same_entity(owner, pl) then
				local is_illu = NPC.IsIllusion(u)
				local is_summon = (not is_illu) and (not Entity.IsHero(u))
				if (is_illu and allow_illus) or (is_summon and allow_summons) then
					Player.AttackTarget(pl, u, target, false, false, false, K.ORDER_ID, false)
					ordered = true
				end
			end
		end
	end
	if ordered then
		state.last_unit_order_at = now
	end
end

-- ============================================================================
-- Unified Pro Puck Combo Engine (v3.3.0 — Full Damage Inside Full Safe Logic!)
--   Cast/Kite/Dodge Architecture: Full Safe (Curved Flank Orb, Back-Hop Rift,
--     Phase Shift, 0-tick Jaunt/Blink, Wind Waker/Eul Bridge, Emergency HP Save)
--   Full Damage Integration: Ethereal Before Spells, Scepter Coil Priority,
--     Full Burst Items & Neutrals, Shard Tap, Jaunt Chase, Refresher Orb Round 2!
-- ============================================================================
-- ============================================================================
-- Pro Combat Positioning & Hazard Scoring Engine (v3.7.0)
--   1. Threat-Aware Blink Landing (12-point ring: clusters, towers, ground AoE)
--   2. High Ground (Z) & Fog / Tree Cover Abuse
--   3. Anti-Cluster (1000u) for Back-Hop Waning Rift & Flank Reposition
--   4. Adaptive Threat Spacing (Axe/Magnus/Slardar/Centaur vs Drow/Sniper)
--   5. Pre-Phase Shift Facing Turn (0.00s Zero-Turn Blink Exit)
--   6. Triangle Reposition (~120 deg alternating flank axis)
-- ============================================================================
function H.refresh_pos_hazards(me, mp, now)
	if not me or not mp then return end
	if state.pos_hazards_at and now >= state.pos_hazards_at and (now - state.pos_hazards_at) < 0.15 then
		return
	end
	state.pos_hazards_at = now
	local my_team = Entity.GetTeamNum(me)
	local towers = {}
	local hazards = {}
	for _, u in ipairs(NPCs.GetAll() or {}) do
		if u and Entity.IsAlive(u) and not Entity.IsDormant(u) then
			local up = Entity.GetAbsOrigin(u)
			if up then
				local d = H.dist2d(mp, up)
				local enemy_u = (Entity.GetTeamNum(u) ~= my_team)
				if enemy_u and d <= 2400 and NPC.IsTower and NPC.IsTower(u) then
					towers[#towers + 1] = H.copy_vec(up)
				end
				if d <= 1800 and enemy_u and (not (NPC.IsCreep and NPC.IsCreep(u))) and (not (NPC.IsStructure and NPC.IsStructure(u))) and (not (NPC.IsCourier and NPC.IsCourier(u))) then
					local mods = NPC.GetModifiers and NPC.GetModifiers(u) or nil
					if mods then
						for mi = 1, #mods do
							local mn = Modifier.GetName(mods[mi])
							local hinfo = mn and K.GROUND_HAZARD_MODS[mn]
							local mnl = mn and mn:lower() or ""
							local is_wheel_thinker = (not (NPC.IsHero and NPC.IsHero(u))) and (mnl:find("ringmaster_wheel", 1, true) ~= nil)
							if hinfo or is_wheel_thinker then
								local hr = (hinfo and hinfo.r) or 600
								hazards[#hazards + 1] = { pos = H.copy_vec(up), r = hr }
								if is_wheel_thinker then
									state.wheel_hazards["mod_" .. tostring(Entity.GetIndex(u))] = {
										pos = H.copy_vec(up),
										r = 600,
										active_at = now - 0.1,
										expire_at = now + 0.55,
										locked = true,
									}
								end
							end
						end
					end
				end
			end
		end
	end
	for k, ph in pairs(state.particle_hazards) do
		if now > (ph.expire_at or 0) then
			state.particle_hazards[k] = nil
		end
	end
	for k, wh in pairs(state.wheel_hazards) do
		if now > (wh.expire_at or 0) then
			state.wheel_hazards[k] = nil
		end
	end
	state.pos_towers = towers
	state.hazard_zones_scan = hazards
end

function H.get_adaptive_spacing(me, target, tr, tp, base_dist, max_dist)
	local d = base_dist or 320
	if not ui.pos_threat_spacing or not ui.pos_threat_spacing:Get() then
		return d
	end
	local cap = max_dist or 540
	local want_close = (tr and tr.want_close_r) or 0
	local max_threat = 0
	for h, htr in pairs(state.enemies) do
		if htr.alive and not htr.dormant and htr.pos and (htr.melee_threat_r or 0) > 0
			and not htr.stunned and not htr.is_hex and not htr.silenced then
			if h == target or (tp and H.dist2d(tp, htr.pos) <= 520) then
				if htr.melee_threat_r > max_threat then
					max_threat = htr.melee_threat_r
				end
			end
		end
	end
	if max_threat > 0 then
		local res = math.min(cap, math.max(d, max_threat))
		if math.abs(res - d) >= 5 then
			H.dbg_throttled("spacing_away", 0.6, string.format("Pos [Spacing]: Melee threat keep %.0fu", res))
		end
		return res
	elseif want_close > 0 then
		local res = math.min(d, want_close)
		if math.abs(res - d) >= 5 then
			H.dbg_throttled("spacing_close", 0.6, string.format("Pos [Spacing]: Close-in %.0fu", res))
		end
		return res
	end
	return d
end

function H.record_flank_angle(target, tp, pt)
	if not tp or not pt then return end
	if H.dist2d(tp, pt) < 60 then return end
	state.last_flank_angle = H.atan2(pt.y - tp.y, pt.x - tp.x)
	state.last_flank_target = target
end

function H.score_position(me, pt, target, tp, esc_pos, now, opts)
	if not pt then return -1e9 end
	opts = opts or {}
	local tags = opts.out_tags
	if tags then
		tags.hg = false
		tags.trees = false
		tags.wall = false
		tags.hazard = false
		tags.spacing = false
		tags.anti_cluster = false
		tags.triangle = false
	end
	local score = 0
	local my_team = Entity.GetTeamNum(me)
	local enemy_fountain = (my_team == Enum.TeamNum.TEAM_RADIANT) and K.FOUNTAIN_DIRE or K.FOUNTAIN_RADIANT

	-- 1. Enemy Fountain & Enemy Towers penalty
	if enemy_fountain and H.dist2d(pt, enemy_fountain) <= 1350 then
		score = score - 1400
	end
	local towers = state.pos_towers or {}
	for i = 1, #towers do
		local td = H.dist2d(pt, towers[i])
		if td <= 820 then
			score = score - 760 - (820 - td) * 0.45
		end
	end

	-- 2. Ground AoE Hazards (Macropyre, Acid Spray, Static Storm, Arena, Chrono, Black Hole, etc.)
	local hlist = state.hazard_zones_scan or {}
	for i = 1, #hlist do
		local hz = hlist[i]
		if hz.pos and H.dist2d(pt, hz.pos) <= (hz.r + 45) then
			score = score - 680
			if tags then tags.hazard = true end
		end
	end
	for _, ph in pairs(state.particle_hazards or {}) do
		if ph.pos and now <= (ph.expire_at or 0) and H.dist2d(pt, ph.pos) <= (ph.r + 45) then
			score = score - 680
			if tags then tags.hazard = true end
		end
	end

	-- 3. Anti-Cluster (1000u) & Melee Disabler Threat Spacing
	local spacing_on = ui.pos_threat_spacing and ui.pos_threat_spacing:Get()
	local anti_cluster = (opts.anti_cluster ~= false)
	for h, htr in pairs(state.enemies) do
		if htr.alive and not htr.dormant and htr.pos then
			local ed = H.dist2d(pt, htr.pos)
			if ed <= 1000 then
				if spacing_on and (htr.melee_threat_r or 0) > 0
					and not htr.stunned and not htr.is_hex and not htr.silenced
					and ed < htr.melee_threat_r then
					local weight = (h == target and opts.ignore_target_threat) and 0.35 or 1.0
					score = score - (520 + (htr.melee_threat_r - ed) * 0.85) * weight
					if tags then tags.spacing = true end
				end
				if anti_cluster and h ~= target and ed < 560 then
					score = score - (560 - ed) * 0.95
					if tags then tags.anti_cluster = true end
				end
			end
		end
	end

	-- 4. High Ground (Z advantage) & Tree / Fog Cover Abuse
	if ui.pos_hg_fog and ui.pos_hg_fog:Get() and opts.use_hg_fog ~= false and tp then
		local pz = H.ground_z(pt.x, pt.y, pt.z or tp.z)
		local dz = pz - (tp.z or pz)
		if dz >= 60 then
			score = score + 260
			if tags then tags.hg = true end
		elseif dz <= -60 then
			score = score - 95
		end
		if pt ~= nil and Trees and type(Trees.InRadius) == "function" then
			local tlist = Trees.InRadius(pt, 240, true)
			if type(tlist) == "table" then
				if #tlist >= 2 then
					score = score + 145
					if tags then tags.trees = true end
				end
			else
				H.dbg_throttled("trees_api_err", 10.0, "Pos [HG/Fog]: Trees.InRadius returned " .. type(tlist))
			end
		else
			H.dbg_throttled("trees_api_miss", 15.0, "Pos [HG/Fog]: Trees.InRadius unavailable in API")
		end
		if GridNav and type(GridNav.IsTraversable) == "function" then
			local mid = Vector((pt.x + tp.x) * 0.5, (pt.y + tp.y) * 0.5, pz)
			if not GridNav.IsTraversable(mid) then
				score = score + 95
				if tags then tags.wall = true end
			end
		end
	end

	-- 5. Triangle Reposition (~120 deg shift around target from previous flank axis)
	if ui.triangle_kite and ui.triangle_kite:Get() and opts.use_triangle and tp
		and state.last_flank_angle and (state.last_flank_target == target) then
		local ang = H.atan2(pt.y - tp.y, pt.x - tp.x)
		local diff = math.abs(ang - state.last_flank_angle)
		if diff > math.pi then diff = (math.pi * 2) - diff end
		if diff >= 1.55 and diff <= 2.65 then
			score = score + 230
			if tags then tags.triangle = true end
		elseif diff < 0.70 then
			score = score - 150
		end
	end

	-- 6. Mild escape / safety bias
	if esc_pos then
		score = score - H.dist2d(pt, esc_pos) * 0.04
	end
	return score
end

-- Threat-Aware 12-Point Ring Blink Solver (Features 1, 2, 4, 6)
function H.find_best_blink_pos(me, mp, target, tr, pred_tp, desired_off, b_range, esc_pos, now, use_triangle)
	if not mp or not pred_tp then return nil end
	H.refresh_pos_hazards(me, mp, now)
	local off = H.get_adaptive_spacing(me, target, tr, pred_tp, desired_off, math.min(540, b_range - 50))
	local max_b = b_range - 16
	local base_ang = H.atan2(mp.y - pred_tp.y, mp.x - pred_tp.x)
	local best_pt, best_sc = nil, -1e9
	local step = (math.pi * 2) / 12
	local dbg_on = (ui.debug and ui.debug:Get()) == true
	local best_tag_str = ""
	local opts = { use_hg_fog = true, use_triangle = (use_triangle == true), anti_cluster = true, out_tags = dbg_on and {} or nil }

	for i = 0, 11 do
		local ang = base_ang + i * step
		local cx = pred_tp.x + math.cos(ang) * off
		local cy = pred_tp.y + math.sin(ang) * off
		local cz = H.ground_z(cx, cy, pred_tp.z)
		local cand = Vector(cx, cy, cz)
		local d_mp = H.dist2d(mp, cand)
		if d_mp <= max_b then
			cand = H.find_traversable_near(mp, cand, max_b)
			if cand and H.dist2d(mp, cand) <= max_b and H.dist2d(cand, pred_tp) <= (off + 170) then
				local sc = H.score_position(me, cand, target, pred_tp, esc_pos, now, opts)
				sc = sc - d_mp * 0.03
				if sc > best_sc then
					best_sc = sc
					best_pt = cand
					if dbg_on then best_tag_str = H.format_pos_tags(opts.out_tags) end
				end
			end
		end
	end

	if best_pt and dbg_on and best_tag_str ~= "" then
		H.dbg_throttled("pos_blink", 0.5, "Pos [Blink]: " .. best_tag_str)
	end
	if not best_pt then
		local pred_d = H.dist2d(mp, pred_tp)
		local jump_d = math.min(math.max(0, pred_d - off), max_b)
		best_pt = H.find_traversable_near(mp, H.extend2d(mp, pred_tp, jump_d, H.get_forward(me)), max_b)
	end
	return best_pt
end

-- Pre-Phase Shift Facing Turn (Feature 5): turns model toward safe flank before Phase Shift for 0.00s Zero-Turn Blink!
function H.try_pre_phase_facing(me, mp, target, tp, esc_pos, now)
	if not ui.pre_phase_facing or not ui.pre_phase_facing:Get() then return false end
	if not me or not mp or H.is_phased(me) or H.is_self_cycloned(me) or H.is_hero_channelling(me) then return false end
	if state.pending_cast or NPC.IsAttacking(me) or H.queue_len() >= 2 then return false end
	if (now - (state.last_pre_face_at or 0)) < 0.16 then return false end

	if H.is_rooted_or_leashed(me) then return false end
	local blink_ent = select(1, H.get_action_entity(me, "blink"))
	local phase_ent = select(1, H.get_action_entity(me, "phase"))
	local phase_dur = (phase_ent and Ability.GetLevelSpecialValueFor(phase_ent, "duration")) or 1.0
	if phase_dur <= 0 then phase_dur = 1.0 end
	if not blink_ent or (Ability.GetCooldown(blink_ent) or 99) > (phase_dur - 0.10) then return false end

	local face_pt = tp and H.combo_safe_flank_pos(me, mp, tp, esc_pos, 720, target) or esc_pos
	if not face_pt or H.is_facing_pos(me, face_pt, 0.80) then return false end

	local step_pt = H.extend2d(mp, face_pt, 45)
	NPC.MoveTo(me, step_pt, false, false, false, false, K.ORDER_ID, false)
	state.last_pre_face_at = now
	state.last_move_at = now
	H.dbg("Pre-Phase Facing: turning toward safe flank for 0-turn Blink!")
	return true
end

function H.combo_pick_safe_flank_sign(me, mp, tp, esc_pos, target)
	local now = H.now()
	H.refresh_pos_hazards(me, mp, now)
	local fx, fy, fl = H.norm2d(tp.x - mp.x, tp.y - mp.y)
	if fl < 1 then fx, fy = 1, 0 end
	local lx, ly = -fy, fx
	local rx, ry = fy, -fx

	local p_left = Vector(tp.x + lx * 720, tp.y + ly * 720, mp.z)
	local p_right = Vector(tp.x + rx * 720, tp.y + ry * 720, mp.z)
	local opts = { use_hg_fog = true, use_triangle = true, anti_cluster = true }
	local score_l = H.score_position(me, p_left, target, tp, esc_pos, now, opts)
	local score_r = H.score_position(me, p_right, target, tp, esc_pos, now, opts)
	local cp = Input.GetWorldCursorPos()
	if cp then
		score_l = score_l - H.dist2d(p_left, cp) * 0.05
		score_r = score_r - H.dist2d(p_right, cp) * 0.05
	end
	if GridNav and type(GridNav.IsTraversable) == "function" then
		if GridNav.IsTraversable(p_left) then score_l = score_l + 120 end
		if GridNav.IsTraversable(p_right) then score_r = score_r + 120 end
	end
	return (score_l >= score_r) and 1 or -1
end

-- Safe combat flank position (~540..850u from enemy, scoring 8 angles for Anti-Cluster, HG/Fog, Hazards & Triangle!)
function H.combo_safe_flank_pos(me, mp, tp, esc_pos, desired_dist, target)
	local d_want = desired_dist or 760
	if not tp then
		return H.find_traversable_near(mp, H.extend2d(mp, esc_pos, d_want), d_want + 60)
	end
	local now = H.now()
	H.refresh_pos_hazards(me, mp, now)
	local use_anti = (ui.pos_anti_cluster_rift and ui.pos_anti_cluster_rift:Get())
		or (ui.pos_hg_fog and ui.pos_hg_fog:Get())
		or (ui.triangle_kite and ui.triangle_kite:Get())

	if use_anti then
		local base_ang = H.atan2(mp.y - tp.y, mp.x - tp.x)
		local best_pt, best_sc = nil, -1e9
		local step = (math.pi * 2) / 8
		local dbg_on = (ui.debug and ui.debug:Get()) == true
		local best_tag_str = ""
		local opts = { use_hg_fog = true, use_triangle = true, anti_cluster = true, out_tags = dbg_on and {} or nil }
		for i = 0, 7 do
			local ang = base_ang + i * step
			local cx = tp.x + math.cos(ang) * d_want
			local cy = tp.y + math.sin(ang) * d_want
			local cand = H.find_traversable_near(mp, Vector(cx, cy, H.ground_z(cx, cy, tp.z)), 1200)
			if cand and H.dist2d(mp, cand) <= 1220 then
				local sc = H.score_position(me, cand, target, tp, esc_pos, now, opts)
				if sc > best_sc then
					best_sc = sc
					best_pt = cand
					if dbg_on then best_tag_str = H.format_pos_tags(opts.out_tags) end
				end
			end
		end
		if best_pt then
			if dbg_on and best_tag_str ~= "" then
				H.dbg_throttled("pos_flank", 0.6, "Pos [Flank]: " .. best_tag_str)
			end
			return best_pt
		end
	end

	local ax, ay, al = H.norm2d(mp.x - tp.x, mp.y - tp.y)
	if al < 1 then ax, ay = 1, 0 end
	local side = H.combo_pick_safe_flank_sign(me, mp, tp, esc_pos, target)
	local px, py = -ay * side, ax * side
	local dx, dy = H.norm2d(ax * 0.78 + px * 0.62, ay * 0.78 + py * 0.62)
	local target_pt = Vector(tp.x + dx * d_want, tp.y + dy * d_want, mp.z)
	return H.find_traversable_near(mp, target_pt, 1200)
end

-- Unified Pro Curved Orb: deals max damage through target AND curves tightly (~3.0s compact arc, never flies too far away!)
function H.compute_pro_curve_orb(me, mp, target, tr, pred, esc_pos, orb_ent, orb_max, emergency, coil_active)
	local is_vec = orb_ent ~= nil and H.has_behavior(orb_ent, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_VECTOR_TARGETING)
	local side = (pred and H.combo_pick_safe_flank_sign(me, mp, pred, esc_pos, target)) or 1

	if emergency or not pred then
		local base_pt = H.compute_smart_escape_orb_pos(me, mp, esc_pos, target, pred)
		if not is_vec then
			return base_pt, nil
		end
		local cast_pos = H.extend2d(mp, base_pt, 450)
		local fx, fy = H.norm2d(cast_pos.x - mp.x, cast_pos.y - mp.y)
		local ang = 1.95 * side
		local ca, sa = math.cos(ang), math.sin(ang)
		local vec_end = Vector(cast_pos.x + (fx * ca - fy * sa) * 500, cast_pos.y + (fx * sa + fy * ca) * 500, cast_pos.z)
		return cast_pos, vec_end
	end

	local fx, fy, fl = H.norm2d(pred.x - mp.x, pred.y - mp.y)
	if fl < 1 then fx, fy = 1, 0 end
	local px, py = -fy * side, fx * side

	if is_vec then
		-- FULL MAX-DAMAGE Curveball arc: aim past target (+55u flank offset, well inside 225u Orb radius = 100% hit!)
		-- and drag a wide ~100° perpendicular vector (740-880u) for MAXIMUM Curveball bonus damage + clean flank Jaunt!
		local clip_pt = Vector(pred.x + px * 55, pred.y + py * 55, pred.z)
		local d_clip = H.dist2d(mp, clip_pt)
		local cast_d = math.min(math.min(1050, orb_max - 200), math.max(580, d_clip + 260))
		local cast_pos = H.extend2d(mp, clip_pt, cast_d)
		local ang = (coil_active and 1.82 or 1.72) * side
		local vec_len = coil_active and 740 or 880
		local ca, sa = math.cos(ang), math.sin(ang)
		local rx, ry = fx * ca - fy * sa, fx * sa + fy * ca
		local vec_end = Vector(cast_pos.x + rx * vec_len, cast_pos.y + ry * vec_len, cast_pos.z)
		return cast_pos, vec_end
	end

	-- Non-Curveball straight Orb: fire through target or compact 700u flank if target is in our face
	local d_pred = H.dist2d(mp, pred)
	if d_pred <= 480 and not coil_active then
		local ang = 1.85 * side
		local ca, sa = math.cos(ang), math.sin(ang)
		local rx, ry = fx * ca - fy * sa, fx * sa + fy * ca
		return Vector(mp.x + rx * 700, mp.y + ry * 700, mp.z), nil
	end
	local aim_d = math.min(orb_max - 40, math.max(580, d_pred + 240))
	return H.extend2d(mp, pred, aim_d), nil
end

function H.combo_build_ctx(me, target, now, break_phase)
	local mp = Entity.GetAbsOrigin(me)
	local fwd = H.get_forward(me)
	local esc_pos = H.get_escape_target_pos(me)
	local tr = target and state.enemies[target] or nil
	local tp = (target and tr) and H.target_pos(target, tr) or nil
	local dist = (mp and tp) and H.dist2d(mp, tp) or math.huge

	local has_scepter = (NPC.HasScepter and NPC.HasScepter(me))
		or NPC.HasModifier(me, "modifier_item_ultimate_scepter")
		or NPC.HasModifier(me, "modifier_item_ultimate_scepter_consumed")
		or (NPC.GetItem(me, "item_ultimate_scepter", true) ~= nil)
	local coil_pierce = H.has_coil_bkb_pierce(me)
	local my_hp = H.hp_pct(me)

	local nearby_enemies = 0
	local danger_close = false
	local enemy_attacking_near = false
	local closest_enemy_d = math.huge
	local coil_active = (tr ~= nil and tr.is_coiled == true)
	local coil_rem = (tr ~= nil and tr.is_coiled and (tr.coil_end or 0) > now) and (tr.coil_end - now) or 0
	for h, htr in pairs(state.enemies) do
		if htr.alive and not htr.dormant and htr.pos and mp then
			local ed = H.dist2d(mp, htr.pos)
			if ed < closest_enemy_d then closest_enemy_d = ed end
			if ed <= 950 then nearby_enemies = nearby_enemies + 1 end
			if ed <= 750 then danger_close = true end
			if ed <= 680 and not htr.stunned and not htr.is_hex and (NPC.IsAttacking(h) or (htr.is_casting == true)) then
				enemy_attacking_near = true
			end
			if htr.is_coiled and ed <= 1400 then
				local in_scepter_r = (not state.coil_cast_pos) or (H.dist2d(state.coil_cast_pos, htr.pos) <= 785)
				if in_scepter_r then
					coil_active = true
					if (htr.coil_end or 0) > now then
						local r_c = htr.coil_end - now
						if r_c > coil_rem then coil_rem = r_c end
					end
				end
			end
		end
	end
	local coil_dur_val = H.get_coil_duration(me)
	local cast_rem = ((state.coil_cast_at or 0) > 0) and math.max(0, coil_dur_val - (now - state.coil_cast_at)) or 0
	if (not coil_active) and cast_rem > 0.4
		and state.coil_cast_pos and tp and H.dist2d(state.coil_cast_pos, tp) <= 640 then
		coil_active = true
		if cast_rem > coil_rem then coil_rem = cast_rem end
	elseif coil_active and coil_rem <= 0 and cast_rem > 0 then
		coil_rem = cast_rem
	end
	-- Only treat Scepter Coil as worth self-cycloning when at least 1.5s of Coil remains
	local scepter_coil_active = has_scepter and coil_active and (coil_rem >= 1.5)
	local incoming_threat = (next(state.targeted_projs) ~= nil) or (next(state.phase_casts) ~= nil)

	local ok_rift, rift = H.can_cast_action(me, "rift", break_phase)
	local r_dist, r_rad = H.get_rift_stats(me, rift or H.get_action_entity(me, "rift"))
	local ok_coil, coil = false, nil
	if not state.poke_no_coil then
		ok_coil, coil = H.can_cast_action(me, "coil", break_phase)
	end
	local c_range, c_rad = H.get_coil_stats(me, coil or H.get_action_entity(me, "coil"))
	local ok_orb, orb = H.can_cast_action(me, "orb", break_phase)
	local ok_jaunt, jaunt = H.can_cast_action(me, "jaunt", true)
	local ok_blink, blink = false, nil
	if ui.items_enable:Get() then
		ok_blink, blink = H.can_cast_action(me, "blink", true)
	end

	local orb_rem = H.orb_remaining_time(now)
	local orb_dist = (state.orb and state.orb.pos and mp) and H.dist2d(mp, state.orb.pos) or 0
	local orb_to_enemy = (state.orb and state.orb.pos and tp) and H.dist2d(state.orb.pos, tp) or orb_dist

	local hard_rem = (tr and math.max(0, (tr.hard_disable_end or 0) - now)) or 0
	local air_rem = (tr and math.max(0, (tr.cyclone_end or 0) - now)) or 0
	if target and state.eul_flight and state.eul_flight.target == target and now < state.eul_flight.expire_at then
		air_rem = math.max(air_rem, math.max(0, state.eul_flight.lift_end - now))
	end

	local sit = (target and tr and tp) and H.analyze_combat_situation(me, target, tr, tp, dist, now) or nil

	return {
		me = me,
		target = target,
		now = now,
		break_phase = break_phase == true,
		mp = mp,
		fwd = fwd,
		esc_pos = esc_pos,
		tr = tr,
		tp = tp,
		dist = dist,
		my_hp = my_hp,
		exit_hp = ui.elusive_exit_hp:Get() or 25,
		has_scepter = has_scepter,
		coil_pierce = coil_pierce,
		coil_active = coil_active,
		scepter_coil_active = scepter_coil_active,
		nearby_enemies = nearby_enemies,
		danger_close = danger_close,
		enemy_attacking_near = enemy_attacking_near,
		incoming_threat = incoming_threat,
		closest_enemy_d = closest_enemy_d,
		use_coil = (not state.poke_no_coil) and ui.combo_abilities:Get(K.SPELLS.coil.menu),
		use_rift = ui.combo_abilities:Get(K.SPELLS.rift.menu),
		use_orb = ui.combo_abilities:Get(K.SPELLS.orb.menu),
		use_jaunt = ui.combo_abilities:Get(K.SPELLS.jaunt.menu),
		ok_rift = ok_rift,
		rift = rift,
		r_dist = r_dist,
		r_rad = r_rad,
		ok_coil = ok_coil,
		coil = coil,
		c_range = c_range,
		c_rad = c_rad,
		ok_orb = ok_orb,
		orb = orb,
		ok_jaunt = ok_jaunt,
		jaunt = jaunt,
		ok_blink = ok_blink,
		blink = blink,
		orb_rem = orb_rem,
		orb_dist = orb_dist,
		orb_to_enemy = orb_to_enemy,
		hard_rem = hard_rem,
		air_rem = air_rem,
		target_locked = (tr ~= nil) and (tr.silenced or hard_rem > 0.25 or tr.is_hex),
		sit = sit,
	}
end

function H.combo_mark_safe_cast(now, id)
	state.safe_casts = (state.safe_casts or 0) + 1
	if id then
		if not state.safe_used then state.safe_used = {} end
		state.safe_used[id] = true
	end
end

-- Reposition Blink: blinks to a safe COMBAT FLANK (~760u from enemy) so Puck keeps fighting; max range on Emergency HP!
function H.combo_cast_reposition_blink(ctx, allow_in_phase, emergency)
	if not ctx.ok_blink or not ctx.blink then return false end
	local b_range = H.get_blink_max_range(ctx.me, ctx.blink) - 20
	local blink_pt = nil
	if emergency then
		if allow_in_phase and ui.escape_facing_blink:Get() and (ctx.danger_close or next(state.targeted_projs) ~= nil) and ctx.fwd then
			local bx, by = ctx.mp.x + ctx.fwd.x * b_range, ctx.mp.y + ctx.fwd.y * b_range
			blink_pt = H.find_traversable_near(ctx.mp, Vector(bx, by, H.ground_z(bx, by, ctx.mp.z)), b_range + 10)
		end
		if not blink_pt then
			blink_pt = H.find_traversable_near(ctx.mp, H.extend2d(ctx.mp, ctx.esc_pos, b_range, ctx.fwd), b_range + 10)
		end
	else
		-- During 1v1 Dream Coil, stay on safe combat edge (~540u); in 1v2+ or without Coil, blink to safe flank (~820u)!
		local want_flank_d = (ctx.coil_active and ctx.nearby_enemies <= 1) and 540 or 820
		local flank_pt = H.combo_safe_flank_pos(ctx.me, ctx.mp, ctx.tp, ctx.esc_pos, want_flank_d, ctx.target)
		if flank_pt then
			local d_f = H.dist2d(ctx.mp, flank_pt)
			blink_pt = (d_f <= b_range) and flank_pt or H.find_traversable_near(ctx.mp, H.extend2d(ctx.mp, flank_pt, b_range, ctx.fwd), b_range + 10)
		end
	end
	if not blink_pt then return false end

	local sent, sent_ent, used_pos = H.cast_order(ctx.me, "blink", nil, blink_pt, true)
	if sent then
		state.escape_blinked_at = ctx.now
		state.safe_casts = 0
		state.safe_used = {}
		if (not emergency) and ctx.tp then
			H.record_flank_angle(ctx.target, ctx.tp, used_pos or blink_pt)
		end
		H.begin_pending_cast(ctx.me, "blink", sent_ent, nil, used_pos, ctx.now, false)
		H.dbg(emergency and "Combo: Emergency Escape Blink!" or "Combo: Flank Reposition Blink!")
		return true
	end
	return false
end

-- Active Phase Shift controller during Combo (dodge-only: hold until dodged threat passes, then resume combo immediately)
function H.combo_handle_phase(me, target, now)
	if not H.is_phased(me) then
		return false, false
	end

	if (state.dodge_phase_until or 0) > now then
		return true, false
	end
	if (state.dodge_release_until or 0) > now then
		return false, true
	end
	if ui.keep_phase:Get() then
		return true, false
	end

	return false, true
end

-- Fire all ready 0-tick NO_TARGET amps (Shiva, Veil) in a single tick with ZERO stall!
function H.combo_fire_instant_amps(ctx)
	if not ui.items_enable:Get() or not ctx.target or not ctx.tr then return 0 end
	if ctx.tr.invuln or ctx.tr.out_of_game or ctx.tr.immune or ctx.air_rem > 0.35 then return 0 end
	local fired = 0
	local ids = { "shiva", "veil" }
	for i = 1, #ids do
		local id = ids[i]
		local def = K.ITEMS[id]
		if def and H.is_hud_item_enabled(id, "off") and not (state.safe_used and state.safe_used[id]) then
			local ok, ent = H.can_cast_action(ctx.me, id, ctx.break_phase)
			if ok and ent then
				local r = H.spell_cast_range(ctx.me, ent, def, id)
				local gate = (id == "shiva") and math.max(820, r - 30) or (r - 15)
				local already = (id == "veil") and (not ctx.tr.dormant) and NPC.HasModifier(ctx.target, "modifier_item_veil_of_discord_debuff")
				if (not already) and ctx.dist <= gate then
					if H.cast_smart_item(ctx.me, id, ctx.target, ctx.tr, ctx.now, true, ctx.break_phase) then
						fired = fired + 1
						H.combo_mark_safe_cast(ctx.now, id)
					end
				end
			end
		end
	end
	return fired
end

-- Explicitly cast Ethereal Blade before spells (honors Scepter Hold Ethereal & Linken/Lotus/BKB safety!)
function H.combo_cast_ethereal_direct(ctx)
	if not ui.items_enable:Get() or not H.is_hud_item_enabled("ethereal", "off") then return false end
	if state.safe_used and state.safe_used.ethereal then return false end
	if not ctx.target or not ctx.tr or ctx.tr.dormant or ctx.tr.invuln or ctx.tr.out_of_game or ctx.tr.immune then return false end
	if ctx.air_rem > 0.25 or H.is_eblade_in_flight(ctx.target, ctx.now) then return false end
	if NPC.HasModifier(ctx.target, "modifier_item_ethereal_blade_ethereal") then return false end

	if (not state.poke_no_coil) and ctx.has_scepter and ui.scepter_block_eblade:Get() then
		local recent_coil = (ctx.now - (state.coil_cast_at or 0)) <= 6.2
		local coil_ready = ctx.use_coil and ctx.ok_coil
		local low_finish = (Entity.GetHealth(ctx.target) or 9999) <= 350 and H.can_magic_kill_now(ctx.me, ctx.target, ctx.tr)
		if (ctx.tr.is_coiled or coil_ready or recent_coil) and not low_finish then
			return false
		end
	end

	local ok, ent = H.can_cast_action(ctx.me, "ethereal", ctx.break_phase)
	if not ok or not ent then return false end
	if H.shield_blocks_action(ctx.me, "ethereal", ent, K.ITEMS.ethereal, ctx.target, ctx.tr, ctx.now) then return false end
	local r = H.spell_cast_range(ctx.me, ent, K.ITEMS.ethereal, "ethereal") + 15
	if ctx.dist > r then return false end

	if H.cast_smart_item(ctx.me, "ethereal", ctx.target, ctx.tr, ctx.now, true, ctx.break_phase) then
		H.combo_mark_safe_cast(ctx.now, "ethereal")
		return true
	end
	return false
end

function H.poke_is_target_blocked(target, tr, now)
	if not target or not tr then return true end
	if tr.immune or tr.invuln or tr.out_of_game or ((tr.cyclone_end or 0) > now) then
		return true
	end
	if Entity.IsEntity(target) and not Entity.IsDormant(target) then
		local ms = Enum.ModifierState
		if NPC.HasState(target, ms.MODIFIER_STATE_DEBUFF_IMMUNE)
			or NPC.HasState(target, ms.MODIFIER_STATE_MAGIC_IMMUNE)
			or NPC.HasState(target, ms.MODIFIER_STATE_INVULNERABLE)
			or NPC.HasState(target, ms.MODIFIER_STATE_OUT_OF_GAME)
			or H.has_any_mod(target, K.CYCLONE_MODS)
			or H.has_any_mod(target, K.BANISH_MODS)
			or NPC.HasModifier(target, "modifier_black_king_bar_immune")
			or NPC.HasModifier(target, "modifier_life_stealer_rage")
			or NPC.HasModifier(target, "modifier_juggernaut_blade_fury") then
			return true
		end
	end
	return false
end

function H.combo_cast_blink_in(ctx)
	local b_ok, b_ent
	if state.poke_no_coil then
		local orb_live = (state.orb ~= nil)
			and (state.orb.is_escape == true or (ctx.now - (state.poke_orb_thrown_at or 0)) <= 1.25)
			and ctx.orb_rem > (0.35 + H.ping())
		if (not orb_live) or H.poke_is_target_blocked(ctx.target, ctx.tr, ctx.now) then
			return false
		end
		if H.is_rooted_or_leashed(ctx.me) then return false end
		b_ok, b_ent = H.can_cast_action(ctx.me, "blink", ctx.break_phase)
		if not b_ok or not b_ent or not ctx.tr or ctx.tr.dormant then return false end
	else
		b_ok, b_ent = H.is_blink_ready(ctx.me, ctx.break_phase)
		if not b_ok or not b_ent or not ctx.tr or ctx.tr.dormant then return false end
	end
	local bm = ui.blink_mode:Get() -- 0=Off, 1=Initiate, 2=Smart
	if (not state.poke_no_coil) and bm == 0 then return false end

	local atk_r = (NPC.GetAttackRange(ctx.me) or 550) + (NPC.GetAttackRangeBonus(ctx.me) or 0)
	local base_off = H.clamp(ui.blink_safe_dist:Get(), 0, 350)
	local b_range = H.get_blink_max_range(ctx.me, b_ent)

	local base_reach
	if ctx.use_rift and ctx.ok_rift then
		base_reach = math.min(ctx.r_dist + ctx.r_rad - 60, 680)
	elseif ctx.use_coil and ctx.ok_coil then
		base_reach = math.min(ctx.c_range, 720)
	else
		base_reach = math.max(550, atk_r)
	end
	local min_item_r = math.huge
	if ui.items_enable:Get() then
		for _, mname in ipairs(ui.items:ListEnabled() or {}) do
			local iid, idef = H.find_item_by_menu(mname)
			if iid and idef and ((state.poke_no_coil and (idef.range or 0) >= 350 and iid ~= "refresher" and iid ~= "eul" and iid ~= "wind_waker" and iid ~= "meteor_hammer" and iid ~= "starforge")
				or ((not state.poke_no_coil) and K.PRE_SPELL_ITEMS[iid])) then
				local iok, ient = H.can_cast_action(ctx.me, iid, ctx.break_phase)
				if iok and ient then
					local ir = H.spell_cast_range(ctx.me, ient, idef, iid)
					if ir > 0 and ir < min_item_r then min_item_r = ir end
				end
			end
		end
	end

	-- Safe outer-edge Blink: lands on outer cast edge (380-520u in Poke Combo; 320-440u in normal Combo)
	local desired_off
	if state.poke_no_coil then
		local poke_cap = math.min(base_reach, min_item_r - 40)
		desired_off = H.clamp(math.max(380, poke_cap), 380, 520)
	elseif ui.safe_rift_hop:Get() and ctx.use_rift and ctx.ok_rift then
		desired_off = math.min(math.max(base_off, 320), math.max(280, ctx.r_rad - 60))
	else
		desired_off = math.max(base_off, math.min(440, math.min(base_reach - 40, min_item_r - 35)))
	end
	local smart_reach = math.max(700, math.min(base_reach, min_item_r))

	local want_blink = false
	if state.poke_no_coil then
		want_blink = (not state.combo_engaged) and ctx.dist > (desired_off + 75) and ctx.dist <= (b_range + 320)
	elseif bm == 1 then
		want_blink = (not state.combo_engaged) and ctx.dist > (desired_off + 150) and ctx.dist <= (b_range + 320)
	elseif bm == 2 then
		want_blink = ctx.dist > smart_reach and ctx.dist <= (b_range + 320)
	end
	if not want_blink then return false end

	local pred_tp = H.predict_enemy_pos(ctx.target, 0.08 + H.ping(), ctx.now) or ctx.tp
	local blink_pt
	if state.poke_no_coil or (ui.pos_threat_blink and ui.pos_threat_blink:Get()) then
		local safe_esc = state.poke_no_coil and ((ui.escape_dir and ui.escape_dir:Get() == 1) and H.get_fountain_pos(ctx.me) or ctx.esc_pos) or ctx.esc_pos
		blink_pt = H.find_best_blink_pos(ctx.me, ctx.mp, ctx.target, ctx.tr, pred_tp, desired_off, b_range, safe_esc, ctx.now, not state.poke_no_coil)
	else
		local eff_off = H.get_adaptive_spacing(ctx.me, ctx.target, ctx.tr, pred_tp, desired_off, math.min(540, b_range - 50))
		local pred_d = H.dist2d(ctx.mp, pred_tp)
		local jump_d = math.min(math.max(0, pred_d - eff_off), b_range - 18)
		blink_pt = H.find_traversable_near(ctx.mp, H.extend2d(ctx.mp, pred_tp, jump_d, ctx.fwd), b_range - 10)
	end
	local sent, sent_ent, used_pos = H.cast_order(ctx.me, "blink", nil, blink_pt, true)
	if sent then
		H.record_flank_angle(ctx.target, pred_tp, used_pos or blink_pt)
		H.begin_pending_cast(ctx.me, "blink", sent_ent, ctx.target, used_pos, ctx.now, true)
		H.dbg("Combo: Threat-Aware Blink (" .. (ctx.sit and ctx.sit.label or "STD") .. ")")
		return true
	end
	return false
end

function H.combo_cast_coil(ctx)
	if not ctx.use_coil or not ctx.ok_coil or not ctx.coil or not ctx.tr then return false end
	if state.safe_used and state.safe_used.coil then return false end
	local land_now = ctx.air_rem > 0 and ctx.air_rem <= (0.14 + H.ping())
	if (ctx.tr.invuln or ctx.tr.out_of_game) and not land_now then return false end
	local reeng_c = ui.reengage_timer and ui.reengage_timer:Get()
	local bkb_win_c = reeng_c and (0.14 + H.ping()) or (0.10 + H.ping())
	local bkb_expiring = (ui.shield_smart:Get() or reeng_c) and (ctx.tr.bkb_end or 0) > ctx.now and ((ctx.tr.bkb_end - ctx.now) <= bkb_win_c)
	if ctx.tr.immune and (not ctx.coil_pierce) and (not bkb_expiring) then return false end
	if ctx.dist > (ctx.c_range + ctx.c_rad - 25) then return false end

	local min_e = ui.coil_min_combo:Get() or 1
	local pred = (ctx.tr.invuln or ctx.tr.out_of_game) and ctx.tp or (H.predict_enemy_pos(ctx.target, 0.10 + H.ping(), ctx.now) or ctx.tp)
	local aim = H.cluster_aim(ctx.me, ctx.target, pred, ctx.c_rad - 15, 0.48)
	local cast_pt = (H.dist2d(ctx.mp, aim) <= ctx.c_range - 10) and aim or H.extend2d(ctx.mp, aim, ctx.c_range - 10, ctx.fwd)

	local hit_count = 1
	for h, htr in pairs(state.enemies) do
		if h ~= ctx.target and htr.alive and not htr.dormant and not htr.invuln and not htr.out_of_game
			and htr.pos and H.is_real_enemy_hero(h)
			and (not htr.immune or ctx.coil_pierce)
			and H.dist2d(cast_pt, htr.pos) <= (ctx.c_rad + 20) then
			hit_count = hit_count + 1
		end
	end
	if hit_count < min_e then return false end

	local sent, sent_ent, used_pos = H.cast_order(ctx.me, "coil", nil, cast_pt, true)
	if sent then
		state.coil_cast_pos = H.copy_vec(used_pos or cast_pt)
		state.coil_cast_at = ctx.now
		H.begin_pending_cast(ctx.me, "coil", sent_ent, ctx.target, used_pos, ctx.now, true)
		H.combo_mark_safe_cast(ctx.now, "coil")
		local extra_c = (bkb_expiring and " [BKB_END]" or "") .. ((ctx.has_scepter and ui.scepter_coil_first:Get()) and " [SCEPTER_FIRST]" or "")
		H.dbg("Combo: Dream Coil x" .. hit_count .. " [" .. (ctx.sit and ctx.sit.label or "STD") .. "]" .. extra_c)
		return true
	end
	return false
end

function H.combo_cast_rift(ctx)
	if not ctx.use_rift or not ctx.ok_rift or not ctx.rift or not ctx.tr then return false end
	if state.safe_used and state.safe_used.rift then return false end
	local cyclone_land = (ctx.tr.invuln or ctx.tr.out_of_game) and ctx.air_rem > 0 and ctx.air_rem <= (0.14 + H.ping())
	if (ctx.tr.invuln or ctx.tr.out_of_game) and not cyclone_land then return false end
	local reeng_r = ui.reengage_timer and ui.reengage_timer:Get()
	local bkb_win_r = reeng_r and (0.14 + H.ping()) or (0.10 + H.ping())
	local bkb_expiring = (ui.shield_smart:Get() or reeng_r) and (ctx.tr.bkb_end or 0) > ctx.now and ((ctx.tr.bkb_end - ctx.now) <= bkb_win_r)
	if ctx.tr.immune and not bkb_expiring then return false end
	local rooted_me = H.is_rooted_or_leashed(ctx.me)
	local eff_reach = rooted_me and (ctx.r_rad - 25) or (ctx.r_dist + ctx.r_rad - 35)
	if ctx.dist > eff_reach then return false end

	-- Wait for Ethereal Blade projectile impact so Rift gets full +30% magic amp
	if H.is_eblade_in_flight(ctx.target, ctx.now) then return false end

	-- Avoid overlapping active Hex/stun or silence (except lethal execute, Poke Combo, or frame-0 cyclone/banish landing)
	local can_kill = (state.poke_no_coil == true) or (ctx.sit and (ctx.sit.can_kill_now or ctx.sit.simple_kill))
	if (not can_kill) and (not cyclone_land) then
		if ctx.hard_rem > 0.35 or (ctx.tr.silenced and not ctx.tr.is_coiled) then
			return false
		end
	end

	local pred = (ctx.tr.invuln or ctx.tr.out_of_game) and ctx.tp or (H.predict_enemy_pos(ctx.target, 0.10 + H.ping(), ctx.now) or ctx.tp)
	local aim = H.cluster_aim(ctx.me, ctx.target, pred, ctx.r_rad - 25, 0.45)
	local cast_pt = rooted_me and ctx.mp or nil
	local d_aim = H.dist2d(ctx.mp, aim)

	if rooted_me then
		cast_pt = ctx.mp
	elseif ui.safe_rift_hop:Get() then
		-- Anti-Cluster + High Ground / Fog Back-Hop Waning Rift: picks safest empty sector keeping target inside AoE!
		local use_smart_hop = (ui.pos_anti_cluster_rift and ui.pos_anti_cluster_rift:Get())
			or (ui.pos_hg_fog and ui.pos_hg_fog:Get())
		if use_smart_hop then
			H.refresh_pos_hazards(ctx.me, ctx.mp, ctx.now)
		end
		local ax, ay, al = H.norm2d(ctx.mp.x - aim.x, ctx.mp.y - aim.y)
		if al < 1 then ax, ay = 1, 0 end
		local hit_r = ctx.r_rad - 30
		local best_pt, best_score = nil, -1e9
		local angles = use_smart_hop
			and { 0, 0.785, -0.785, 1.571, -1.571, 2.356, -2.356, 3.141 }
			or { 0, 0.45, -0.45, 0.90, -0.90 }
		local fracs = use_smart_hop and { 1.0, 0.58 } or { 1.0, 0.78, 0.56, 0.34 }
		local max_hop = math.max(50, ctx.r_dist - 10)
		local dbg_on = use_smart_hop and (ui.debug and ui.debug:Get()) == true
		local best_tag_str = ""
		local hop_opts = { use_hg_fog = true, use_triangle = false, anti_cluster = (ui.pos_anti_cluster_rift and ui.pos_anti_cluster_rift:Get()), ignore_target_threat = false, out_tags = dbg_on and {} or nil }
		for _, ang in ipairs(angles) do
			local ca, sa = math.cos(ang), math.sin(ang)
			local rx, ry = ax * ca - ay * sa, ax * sa + ay * ca
			for _, frac in ipairs(fracs) do
				local hop = max_hop * frac
				local raw = Vector(ctx.mp.x + rx * hop, ctx.mp.y + ry * hop, ctx.mp.z)
				if H.dist2d(raw, aim) <= (hit_r + 85) then
					local cand = H.find_traversable_near(ctx.mp, raw, ctx.r_dist - 5)
					if cand and H.dist2d(ctx.mp, cand) <= (ctx.r_dist - 3) then
						local dc = H.dist2d(cand, aim)
						if dc <= hit_r then
							local sc = use_smart_hop
								and (H.score_position(ctx.me, cand, ctx.target, aim, ctx.esc_pos, ctx.now, hop_opts) + dc * 0.65)
								or dc
							if sc > best_score then
								best_score = sc
								best_pt = cand
								if dbg_on then best_tag_str = H.format_pos_tags(hop_opts.out_tags) end
							end
						end
					end
				end
			end
		end
		if best_pt and dbg_on and best_tag_str ~= "" then
			H.dbg_throttled("pos_rift", 0.5, "Pos [Rift]: " .. best_tag_str)
		end
		if best_pt then
			cast_pt = best_pt
		elseif d_aim > hit_r then
			local min_step = math.min(d_aim - (hit_r - 15), ctx.r_dist - 10)
			cast_pt = H.find_traversable_near(ctx.mp, H.extend2d(ctx.mp, aim, math.max(20, min_step), ctx.fwd), ctx.r_dist - 5)
		else
			cast_pt = ctx.mp
		end
	else
		local outer_standoff = math.min(260, ctx.r_rad - 55)
		if d_aim > outer_standoff then
			local edge_jump = math.min(d_aim - outer_standoff, ctx.r_dist - 10)
			if edge_jump > 20 then
				cast_pt = H.find_traversable_near(ctx.mp, H.extend2d(ctx.mp, aim, edge_jump, ctx.fwd), ctx.r_dist - 5)
			else
				cast_pt = ctx.mp
			end
		else
			cast_pt = ctx.mp
		end
	end
	if not cast_pt then
		local jump_d = math.min(d_aim, ctx.r_dist - 10)
		cast_pt = H.extend2d(ctx.mp, aim, jump_d, ctx.fwd)
	end

	local sent, sent_ent, used_pos = H.cast_order(ctx.me, "rift", nil, cast_pt, true)
	if sent then
		H.begin_pending_cast(ctx.me, "rift", sent_ent, ctx.target, used_pos, ctx.now, true)
		H.combo_mark_safe_cast(ctx.now, "rift")
		H.dbg((ui.safe_rift_hop:Get() and "Combo: Back-Hop Waning Rift" or "Combo: Waning Rift") .. (bkb_expiring and " [BKB_END]" or ""))
		return true
	end
	return false
end

function H.combo_cast_pro_orb(ctx, emergency)
	if not ctx.use_orb or not ctx.ok_orb or not ctx.orb or state.orb then return false end
	local orb_speed = Ability.GetLevelSpecialValueFor(ctx.orb, "orb_speed") or 750
	if orb_speed <= 0 then orb_speed = 750 end
	local orb_max = Ability.GetLevelSpecialValueFor(ctx.orb, "max_distance") or 1950
	if orb_max <= 0 then orb_max = 1950 end

	local pred = (ctx.target and ctx.tp) and (H.predict_intercept(ctx.me, ctx.target, orb_speed, 0.10 + H.ping(), ctx.now) or ctx.tp) or nil
	local cast_pt, vec_end = H.compute_pro_curve_orb(ctx.me, ctx.mp, ctx.target, ctx.tr, pred, ctx.esc_pos, ctx.orb, orb_max, emergency, ctx.coil_active)
	local sent, sent_ent, used_pos = H.cast_order(ctx.me, "orb", nil, cast_pt, true, vec_end)
	if sent then
		if emergency then
			state.escape_orb_thrown_at = ctx.now
			state.combo_orb_thrown_at = 0
		else
			state.combo_orb_thrown_at = ctx.now
			state.escape_orb_thrown_at = 0
		end
		state.wave_clear_orb_thrown_at = 0
		if (not emergency) and ctx.tp and (vec_end or used_pos) then
			H.record_flank_angle(ctx.target, ctx.tp, vec_end or used_pos)
		end
		H.begin_pending_cast(ctx.me, "orb", sent_ent, ctx.target, used_pos, ctx.now, not emergency)
		H.dbg(vec_end and "Combo: Curved Pro Orb (3.0s Damage + Safe Flank)!" or "Combo: Pro Illusory Orb!")
		return true
	end
	return false
end

function H.combo_has_instant_cc(ctx)
	if not ui.items_enable:Get() or not ctx.target or not ctx.tr then return false end
	local ids = { "hex", "abyssal", "bloodthorn", "orchid" }
	for i = 1, #ids do
		local id = ids[i]
		if H.is_hud_item_enabled(id, "off") and not (state.safe_used and state.safe_used[id]) then
			local ok, ent = H.can_cast_action(ctx.me, id, ctx.break_phase)
			if ok and ent and not H.shield_blocks_action(ctx.me, id, ent, K.ITEMS[id], ctx.target, ctx.tr, ctx.now) then
				local r = H.spell_cast_range(ctx.me, ent, K.ITEMS[id], id) + 15
				if ctx.dist <= r then return true end
			end
		end
	end
	return false
end

function H.combo_dagon_waiting(ctx)
	if not H.is_hud_item_enabled("dagon", "off") or not ctx.tr then return false end
	if state.safe_used and state.safe_used.dagon then return false end
	if ctx.tr.dormant or ctx.tr.invuln or ctx.tr.out_of_game or ctx.air_rem > 0.20 then return false end
	local ok_dg, dg_ent = H.can_cast_action(ctx.me, "dagon", ctx.break_phase)
	if not ok_dg or not dg_ent then return false end
	local r = H.spell_cast_range(ctx.me, dg_ent, K.ITEMS.dagon, "dagon") + 15
	if ctx.dist > r then return false end
	if H.shield_blocks_action(ctx.me, "dagon", dg_ent, K.ITEMS.dagon, ctx.target, ctx.tr, ctx.now) then return false end
	return true
end

function H.combo_cast_item_pass(ctx, pre_spell_only, allow_channel_hammer)
	if not ctx.target or not ctx.tr then return false end
	if pre_spell_only and (ctx.tr.invuln or ctx.tr.out_of_game) then return false end
	local block_hammer = not (allow_channel_hammer == true)
	for _ = 1, 3 do
		local id = H.pick_smart_item(ctx.me, ctx.target, ctx.dist, ctx.tr, ctx.now, pre_spell_only, ctx.break_phase, block_hammer, ctx.sit)
		if not id then break end
		if H.cast_smart_item(ctx.me, id, ctx.target, ctx.tr, ctx.now, true, ctx.break_phase) then
			H.combo_mark_safe_cast(ctx.now, id)
			if not K.INSTANT_SELF_ITEMS[id] then
				return true
			end
		else
			break
		end
	end
	return false
end


-- Feature 7: Off-Target Split Control (Hex / Bloodthorn / Orchid / Abyssal on enemy savers & counter-initiators!)
function H.try_off_target_control(ctx)
	if not ui.off_target_control or not ui.off_target_control:Get() then return false end
	if not ui.items_enable:Get() or ctx.nearby_enemies < 2 then return false end
	if (ctx.now - (state.off_target_cc_at or 0)) < 0.45 then return false end

	local primary_needs_hex = (not ctx.target_locked) and ctx.sit and (ctx.sit.has_bkb_or_manta or ctx.sit.has_escape)
	local cc_ids = primary_needs_hex and { "bloodthorn", "orchid", "abyssal" } or { "hex", "bloodthorn", "orchid", "abyssal" }

	local best_h, best_tr, best_id, best_score = nil, nil, nil, -1
	for h, htr in pairs(state.enemies) do
		if h ~= ctx.target and htr.alive and not htr.dormant and htr.pos and H.is_real_enemy_hero(h)
			and not htr.invuln and not htr.out_of_game and not htr.immune
			and not htr.stunned and not htr.is_hex and not htr.silenced
			and not htr.linken and not htr.lotus then
			local prio = 0
			if htr.channel_spell then prio = prio + 400 end
			if htr.is_saver_threat then prio = prio + 300 end
			if htr.has_setup_stun then prio = prio + 220 end
			if prio > 0 then
				local hd = H.dist2d(ctx.mp, htr.pos)
				if hd <= 920 then
					for ci = 1, #cc_ids do
						local cid = cc_ids[ci]
						if H.is_hud_item_enabled(cid, "off") then
							local ok_c, cent, cdef = H.can_cast_action(ctx.me, cid, ctx.break_phase)
							if ok_c and cent and cdef and not H.shield_blocks_action(ctx.me, cid, cent, cdef, h, htr, ctx.now) then
								local cr = H.spell_cast_range(ctx.me, cent, cdef, cid)
								if hd <= (cr + 10) then
									local sc = prio - hd * 0.15 - ci * 20
									if sc > best_score then
										best_score = sc
										best_h, best_tr, best_id = h, htr, cid
									end
									break
								end
							end
						end
					end
				end
			end
		end
	end

	if best_h and best_id then
		if H.cast_smart_item(ctx.me, best_id, best_h, best_tr, ctx.now, true, ctx.break_phase) then
			state.off_target_cc_at = ctx.now
			H.dbg("Off-Target Split Control: " .. best_id .. " on secondary threat!")
			return true
		end
	end
	return false
end

-- Feature 9: Aegis / Wraith King Reincarnation Re-Engage Window (holds flank spacing & fires frame-0 Coil + Rift!)
function H.handle_reincarnation_window(me, now, cast_only)
	if not ui.reengage_timer or not ui.reengage_timer:Get() then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end

	local best_rec, best_rem = nil, math.huge
	for _, rec in pairs(state.reincarnations or {}) do
		local rem = (rec.finish_at or 0) - now
		if rec.pos and rem >= -0.10 and rem <= 5.2 and H.dist2d(mp, rec.pos) <= 1450 then
			if rem < best_rem then
				best_rem = rem
				best_rec = rec
			end
		end
	end
	if not best_rec then return false end

	local rpos = best_rec.pos
	local dist = H.dist2d(mp, rpos)
	local lead = 0.14 + H.ping()
	local esc_pos = H.get_escape_target_pos(me)

	if best_rem <= lead then
		if (not state.poke_no_coil) and ui.combo_abilities:Get(K.SPELLS.coil.menu) then
			local ok_c, coil = H.can_cast_action(me, "coil", false)
			if ok_c and coil then
				local c_range, c_rad = H.get_coil_stats(me, coil)
				if dist <= (c_range + c_rad - 25) then
					local cast_pt = (dist <= c_range - 10) and rpos or H.extend2d(mp, rpos, c_range - 10)
					local sent, sent_ent, used_pos = H.cast_order(me, "coil", nil, cast_pt, true)
					if sent then
						H.begin_pending_cast(me, "coil", sent_ent, best_rec.unit, used_pos, now, true)
						H.dbg("Re-Engage Timer: Frame-0 Dream Coil on Aegis/Reincarnation!")
						return true
					end
				end
			end
		end
		if ui.combo_abilities:Get(K.SPELLS.rift.menu) then
			local ok_r, rift = H.can_cast_action(me, "rift", false)
			if ok_r and rift then
				local r_dist, r_rad = H.get_rift_stats(me, rift)
				local rooted_me = H.is_rooted_or_leashed(me)
				local reach = rooted_me and (r_rad - 25) or (r_dist + r_rad - 30)
				if dist <= reach then
					local r_pt = mp
					if not rooted_me then
						local off = math.min(260, math.max(80, r_rad - 65))
						local ideal = H.extend2d(rpos, esc_pos, off)
						r_pt = (H.dist2d(mp, ideal) <= (r_dist - 10)) and ideal or H.extend2d(mp, ideal, r_dist - 10)
						r_pt = H.find_traversable_near(mp, r_pt, r_dist - 5) or mp
					end
					local sent, sent_ent, used_pos = H.cast_order(me, "rift", nil, r_pt, true)
					if sent then
						H.begin_pending_cast(me, "rift", sent_ent, best_rec.unit, used_pos, now, true)
						H.dbg("Re-Engage Timer: Frame-0 Waning Rift on Aegis/Reincarnation!")
						return true
					end
				end
			end
		end
		return (cast_only ~= true)
	end

	if cast_only then
		return false
	end

	H.dbg_throttled("reinc_hold", 1.0, string.format("Re-Engage Timer: holding flank (%.2fs)", best_rem))
	if now - state.last_move_at >= 0.14 and H.queue_len() < 2 then
		local hold_pt = H.combo_safe_flank_pos(me, mp, rpos, esc_pos, 560, best_rec.unit)
		if hold_pt and H.dist2d(mp, hold_pt) >= 75 then
			NPC.MoveTo(me, hold_pt, false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = now
		end
	end
	return true
end

-- ============================================================================
-- UNIFIED PRO PUCK COMBO (Full Damage Inside Full Safe Logic!)
-- ============================================================================
function H.run_combo_pro(ctx)
	-- 0. Poke Combo Hard Cutoff inside pro loop: >=0.35s + ping forces instant Ethereal Jaunt
	if state.poke_no_coil and state.orb and ctx.orb_rem <= (0.35 + H.ping()) then
		if H.poke_exit_step(ctx) then return end
	end

	local sit = ctx.sit
	local emergency = (ctx.exit_hp > 0) and (ctx.my_hp <= ctx.exit_hp) and (ctx.danger_close or ctx.dist <= 950)
	local use_auto_repop = ui.elusive_auto_exit:Get()
	local use_ww = ui.elusive_use_windwaker:Get()

	-- 1. EMERGENCY HP SAVE (honors "Emergency Save HP%" immediately!)
	if emergency then
		local orb_safer = (ctx.orb_to_enemy >= ctx.dist + 120) or (ctx.orb_rem <= 0.50 and ctx.orb_to_enemy >= 450 and ctx.orb_to_enemy > ctx.dist)
		if ctx.use_jaunt and ctx.ok_jaunt and state.orb and orb_safer then
			local sent, sent_ent = H.cast_order(ctx.me, "jaunt", nil, nil, true)
			if sent then
				if use_ww and (H.can_cast_action(ctx.me, "wind_waker", true) or H.can_cast_action(ctx.me, "eul", true)) then
					state.ww_after_jaunt_until = ctx.now + 2.5
				end
				H.begin_pending_cast(ctx.me, "jaunt", sent_ent, nil, nil, ctx.now, false)
				H.dbg("Combo: Emergency HP Jaunt!")
				return
			end
		end
		if (not state.orb) and ctx.use_orb and ctx.ok_orb then
			if H.combo_cast_pro_orb(ctx, true) then return end
		end
		-- Phase Shift is reserved strictly for dodging (handled by H.run_auto_dodge)
		if H.combo_cast_reposition_blink(ctx, false, true) then return end
		if H.try_escape_fallen_sky(ctx.me, ctx.mp, ctx.esc_pos, ctx.fwd, false, ctx.now) then return end
		if use_ww then
			local ok_c, cid = H.cast_self_cyclone(ctx.me, ctx.mp, ctx.now, false)
			if ok_c then
				H.dbg("Combo: Emergency HP Self " .. tostring(cid))
				return
			end
		end
		if ctx.now - state.last_move_at >= 0.10 and H.queue_len() < 2 then
			NPC.MoveTo(ctx.me, ctx.esc_pos, false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = ctx.now
		end
		return
	end

	-- 2. ACTIVE CURVED ORB REPOSITION & CHASE JAUNT (lets Orb reach safe ~600u+ flank before Jaunt; queues Wind Waker / Eul right after Jaunt!)
	if (not state.poke_no_coil) and state.orb and (not state.orb.is_manual) and ctx.use_jaunt and ctx.ok_jaunt and ctx.jaunt then
		local orb_age = ctx.now - (state.orb.cast_time or ctx.now)
		local ww_ready = use_ww and (H.can_cast_action(ctx.me, "wind_waker", true) or H.can_cast_action(ctx.me, "eul", true))
		if (use_auto_repop or ww_ready) and orb_age >= 0.70 and ctx.orb_dist >= 380 then
			local can_finish = (sit and (sit.can_kill_now or sit.simple_kill)) == true
			local under_pressure = ctx.nearby_enemies >= 2 or ctx.incoming_threat or ctx.enemy_attacking_near or (ctx.closest_enemy_d <= 500 and ctx.hard_rem <= 0.25)
			local orb_safe = (ctx.orb_to_enemy >= 540)
			local orb_expiring = (not can_finish) and (under_pressure or ctx.scepter_coil_active) and ctx.orb_rem <= 0.45 and (orb_safe or ctx.orb_to_enemy >= 420)
			local enemy_on_me = (ctx.dist <= 480 or ctx.closest_enemy_d <= 460) and (ctx.hard_rem <= 0.25) and (ctx.orb_to_enemy >= 520) and (ctx.orb_to_enemy > ctx.dist + 140)
			local post_dump_flank = (not can_finish) and (under_pressure or ctx.scepter_coil_active) and orb_safe and ctx.orb_to_enemy >= 600 and ctx.orb_to_enemy <= 1400 and orb_age >= 0.85
			if orb_expiring or enemy_on_me or post_dump_flank then
				local sent, sent_ent = H.cast_order(ctx.me, "jaunt", nil, nil, true)
				if sent then
					-- Only queue post-Jaunt self-cyclone under Scepter Coil (>=1.5s left), 1v2+, or incoming threat (not safe 1v1!)
					local has_ww_item = H.can_cast_action(ctx.me, "wind_waker", true)
					local need_ww_after = ww_ready and (ctx.scepter_coil_active or ctx.nearby_enemies >= 2 or ctx.incoming_threat)
						and (has_ww_item or ctx.scepter_coil_active or ctx.incoming_threat)
					if need_ww_after then
						state.ww_after_jaunt_until = ctx.now + 2.5
					else
						state.safe_casts = 0
						state.safe_used = {}
					end
					H.begin_pending_cast(ctx.me, "jaunt", sent_ent, nil, nil, ctx.now, false)
					H.dbg(need_ww_after and "Combo: Curved Orb Jaunt -> queuing instant Self Wind Waker / Eul!" or "Combo: Curved Orb Flank Jaunt!")
					return
				end
			end
		end
		-- Aggressive Jaunt Chase: ONLY finish a genuinely fleeing low-HP target far outside range (>1050u, 1v1, Blink on CD) — NEVER dive under a target mid-fight!
		local tgt_low = (ctx.tr and ctx.tr.hp_pct and ctx.tr.hp_pct <= 40) or (sit and (sit.can_kill_now or sit.simple_kill))
		if ui.jaunt_chase:Get() and tgt_low and (not ctx.ok_blink) and ctx.nearby_enemies <= 1
			and orb_age >= 0.60 and ctx.orb_dist >= 350 and (ctx.exit_hp <= 0 or ctx.my_hp > (ctx.exit_hp + 15)) and ctx.dist > 1050
			and ctx.orb_to_enemy <= 320 and ctx.orb_to_enemy < (ctx.dist - 300) then
			local sent, sent_ent = H.cast_order(ctx.me, "jaunt", nil, nil, true)
			if sent then
				state.safe_casts = 0
				state.safe_used = {}
				H.begin_pending_cast(ctx.me, "jaunt", sent_ent, ctx.target, state.orb.pos, ctx.now, true)
				H.dbg("Combo: Chase Ethereal Jaunt!")
				return
			end
		end
	end

	-- 2B. POKE COMBO PRE-ENGAGE: Safe Escape Illusory Orb BEFORE Blinking in (forbids Blink if Orb on CD or target in BKB/Cyclone, checks real reach without Blink!)
	if state.poke_no_coil and (not state.combo_engaged) then
		if H.poke_is_target_blocked(ctx.target, ctx.tr, ctx.now) then
			if ctx.now - state.last_move_at >= 0.14 and H.queue_len() < 2 then
				local cp = Input.GetWorldCursorPos()
				if cp then
					NPC.MoveTo(ctx.me, cp, false, false, false, false, K.ORDER_ID, false)
					state.last_move_at = ctx.now
				end
			end
			return
		end
		local b_ok_p, b_ent_p = H.can_cast_action(ctx.me, "blink", true)
		local b_rng = (b_ok_p and b_ent_p and not H.is_rooted_or_leashed(ctx.me)) and H.get_blink_max_range(ctx.me, b_ent_p) or 0
		local no_blink_reach = 0
		if ctx.use_rift and ctx.ok_rift then
			local rooted_p = H.is_rooted_or_leashed(ctx.me)
			no_blink_reach = rooted_p and math.max(250, ctx.r_rad - 30) or math.max(380, ctx.r_dist + ctx.r_rad - 45)
		elseif ui.items_enable:Get() then
			for _, mname in ipairs(ui.items:ListEnabled() or {}) do
				local iid, idef = H.find_item_by_menu(mname)
				if iid and idef and iid ~= "refresher" and iid ~= "blink" and iid ~= "meteor_hammer" and iid ~= "starforge" and iid ~= "eul" and iid ~= "wind_waker" then
					local iok, ient = H.can_cast_action(ctx.me, iid, ctx.break_phase)
					if iok and ient then
						local ir = H.spell_cast_range(ctx.me, ient, idef, iid)
						local eff_ir = ((idef.target == "point") and (ir + (idef.aoe_edge or 0)) or ir) - 15
						if eff_ir > no_blink_reach then
							no_blink_reach = eff_ir
						end
					end
				end
			end
		end
		local max_eng = (b_rng > 0) and (b_rng + 340) or no_blink_reach
		local no_blink_pad = (ctx.use_rift and ctx.ok_rift) and 10 or 15

		if not state.orb then
			local orb_ent_raw = H.get_action_entity(ctx.me, "orb")
			local orb_launching = ((ctx.now - (state.poke_orb_thrown_at or 0)) <= 0.55)
				or (orb_ent_raw ~= nil and Ability.IsInAbilityPhase(orb_ent_raw))
			if orb_launching then
				return
			end
			if ctx.use_orb and ctx.ok_orb then
				if max_eng > 0 and ctx.dist <= max_eng then
					local safe_esc = (ui.escape_dir and ui.escape_dir:Get() == 1) and H.get_fountain_pos(ctx.me) or ctx.esc_pos
					if H.cast_smart_escape_orb(ctx.me, ctx.mp, safe_esc, ctx.fwd, ctx.now, false, ctx.target, ctx.tp) then
						state.poke_orb_thrown_at = ctx.now
						H.dbg("Poke Combo: Safe Escape Illusory Orb launched!")
						return
					end
				end
				H.try_attack_or_move(ctx.me, ctx.target, ctx.tr, ctx.now, ctx.break_phase, false)
				return
			end
			-- Orb on CD & no active Orb -> forbid Blink & hold safely outside engage
			if ctx.now - state.last_move_at >= 0.14 and H.queue_len() < 2 then
				local cp = Input.GetWorldCursorPos()
				if cp then
					NPC.MoveTo(ctx.me, cp, false, false, false, false, K.ORDER_ID, false)
					state.last_move_at = ctx.now
				end
			end
			return
		elseif (b_rng == 0 or ctx.dist > (b_rng + 320)) and (no_blink_reach <= 0 or ctx.dist > (no_blink_reach + no_blink_pad)) then
			-- Orb already flying, but NO Blink in range and target is still outside real cast range -> walk closer, do NOT dump/Jaunt prematurely!
			H.try_attack_or_move(ctx.me, ctx.target, ctx.tr, ctx.now, ctx.break_phase, false)
			return
		end
	end

	-- 3. CLOSE-RANGE REACTIVE PRO DODGE (enemy right in melee <= 430u & not CC'd -> Rift Back-Hop or instant Phase Shift, NEVER slow Orb before Phase!)
	local enemy_in_face = (not state.poke_no_coil) and (ctx.dist <= 430 or ctx.closest_enemy_d <= 390) and (ctx.hard_rem <= 0.20) and not ctx.tr.invuln
	if enemy_in_face then
		if ui.safe_rift_hop:Get() and ctx.use_rift and ctx.ok_rift
			and (not H.combo_has_instant_cc(ctx))
			and not (state.safe_used and state.safe_used.rift) then
			if H.combo_cast_rift(ctx) then return end
		end
		-- Phase Shift is reserved strictly for dodging (handled by H.run_auto_dodge)
		if use_auto_repop and ctx.ok_blink then
			if H.combo_cast_reposition_blink(ctx, false, false) then return end
		end
	end

	-- 4. SAFE OUTER-EDGE BLINK ENGAGE (lands on safe spell/kite edge — NEVER face-hugs!)
	if H.combo_cast_blink_in(ctx) then return end

	-- 5. Enemy in Cyclone or Banish: Meteor Hammer (if safe) or frame-0 landing Coil / Rift Back-Hop!
	if (ctx.tr.invuln or ctx.tr.out_of_game) and ctx.air_rem > 0 then
		if state.poke_no_coil and state.combo_engaged and state.orb then
			if H.poke_exit_step(ctx) then return end
		end
		if ctx.closest_enemy_d > 520 and H.combo_cast_item_pass(ctx, false, true) then return end
		if ctx.air_rem <= (0.14 + H.ping()) then
			if H.combo_cast_coil(ctx) then return end
			if H.combo_cast_rift(ctx) then return end
		end
		H.control_units(ctx.me, ctx.target, ctx.now)
		H.try_attack_or_move(ctx.me, ctx.target, ctx.tr, ctx.now, ctx.break_phase, false)
		return
	end

	-- 6. Enemy in BKB: BKB-pierce (Abyssal / lvl-25 Coil / Nullifier) + Re-Engage Timer kiting & frame-0 BKB-expiry Coil/Rift!
	if sit.is_bkb_active then
		local reeng = ui.reengage_timer and ui.reengage_timer:Get()
		local bkb_win = reeng and (0.14 + H.ping()) or (0.10 + H.ping())
		local bkb_ending = (ui.shield_smart:Get() or reeng) and (ctx.tr.bkb_end or 0) > ctx.now and ((ctx.tr.bkb_end - ctx.now) <= bkb_win)
		if H.combo_cast_item_pass(ctx, true, false) then return end
		if (ctx.coil_pierce or bkb_ending) and H.combo_cast_coil(ctx) then return end
		if bkb_ending and H.combo_cast_rift(ctx) then return end
		if H.try_off_target_control(ctx) then return end
		if H.combo_cast_item_pass(ctx, false, false) then return end
		if state.poke_no_coil and state.combo_engaged and state.orb then
			if H.poke_exit_step(ctx) then return end
		end
		if (not state.poke_no_coil) and (not state.orb) and ctx.use_orb and ctx.ok_orb and ctx.dist <= 680 then
			if H.combo_cast_pro_orb(ctx, false) then return end
		end
		if reeng and (not bkb_ending) and ctx.dist < 470 and ctx.now - state.last_move_at >= 0.12 and H.queue_len() < 2 then
			local hold_pt = H.combo_safe_flank_pos(ctx.me, ctx.mp, ctx.tp, ctx.esc_pos, 580, ctx.target)
			if hold_pt then
				NPC.MoveTo(ctx.me, hold_pt, false, false, false, false, K.ORDER_ID, false)
				state.last_move_at = ctx.now
				H.dbg_throttled("bkb_kite", 0.6, string.format("Re-Engage Timer: kiting enemy BKB (%.2fs)", math.max(0, (ctx.tr.bkb_end or 0) - ctx.now)))
				H.control_units(ctx.me, ctx.target, ctx.now)
				return
			end
		end
		H.control_units(ctx.me, ctx.target, ctx.now)
		H.try_attack_or_move(ctx.me, ctx.target, ctx.tr, ctx.now, ctx.break_phase, reeng == true)
		return
	end

	-- 7. UNIFIED FULL DAMAGE BURST INSIDE FULL SAFE LOGIC!
	-- 7A. 0-Tick Instant Amps (Shiva / Veil / Crella's Crozier)
	H.combo_fire_instant_amps(ctx)

	-- 7B. Situational Opener Control (Hex / Abyssal / Nullifier / Bloodthorn / Orchid)
	local scepter_coil_now = ctx.use_coil and ctx.has_scepter and ui.scepter_coil_first:Get()
	local minor_ch = ctx.tr.channel_name and K.NO_COIL_INTERRUPT_CHANNELS[ctx.tr.channel_name]
	local major_chan = sit.is_channeling and not minor_ch
	if (not ctx.target_locked) and (not H.combo_has_instant_cc(ctx))
		and (sit.has_bkb_or_manta or sit.has_escape or major_chan)
		and not ctx.tr.invuln and not ctx.tr.out_of_game then
		if major_chan or sit.is_clustered or scepter_coil_now then
			if H.combo_cast_coil(ctx) then return end
			if H.combo_cast_rift(ctx) then return end
		else
			if H.combo_cast_rift(ctx) then return end
		end
	end
	-- 7B-0. Scepter Coil-First Priority: fire Dream Coil before pre-spell items (Orchid/Ethereal/etc.),
	-- yielding only to Hex/Abyssal in range when an unlocked target has ready BKB/Manta!
	if scepter_coil_now then
		local need_hex_vs_bkb = false
		if (not ctx.target_locked) and (not major_chan) and sit.has_bkb_or_manta then
			local h_ids = { "hex", "abyssal" }
			for hi = 1, #h_ids do
				local hid = h_ids[hi]
				if H.is_hud_item_enabled(hid, "off") and not (state.safe_used and state.safe_used[hid]) then
					local ok_h, hent = H.can_cast_action(ctx.me, hid, ctx.break_phase)
					if ok_h and hent and not H.shield_blocks_action(ctx.me, hid, hent, K.ITEMS[hid], ctx.target, ctx.tr, ctx.now) then
						if ctx.dist <= (H.spell_cast_range(ctx.me, hent, K.ITEMS[hid], hid) + 15) then
							need_hex_vs_bkb = true
							break
						end
					end
				end
			end
		end
		if not need_hex_vs_bkb then
			if H.combo_cast_coil(ctx) then return end
		end
	end

	if H.combo_cast_item_pass(ctx, true, false) then return end

	-- 7C. Scepter Coil-First fallback (fires Coil right after Hex/Abyssal anti-BKB opener, before Rift/Ethereal/Orb!)
	if scepter_coil_now then
		if H.combo_cast_coil(ctx) then return end
	end

	-- 7D. Ethereal Before Spells (fires Ethereal right before Coil/Rift/Orb/Dagon for max magic amp!)
	if state.poke_no_coil or ui.full_dmg_eblade_first:Get() then
		if H.combo_cast_ethereal_direct(ctx) then return end
	end
	if state.poke_no_coil and H.is_eblade_in_flight(ctx.target, ctx.now) then
		if ctx.orb_rem <= (0.35 + H.ping()) then
			if H.poke_exit_step(ctx) then return end
		else
			return
		end
	end

	-- 7E. Dream Coil + Waning Rift Back-Hop
	local coil_first = major_chan
		or sit.is_clustered
		or scepter_coil_now
		or (not ctx.ok_rift)
		or (ctx.dist > ctx.r_dist + ctx.r_rad - 35)

	if coil_first then
		if H.combo_cast_coil(ctx) then return end
		if H.combo_cast_rift(ctx) then return end
	else
		if H.combo_cast_rift(ctx) then return end
		if H.combo_cast_coil(ctx) then return end
	end

	-- 7E-2. Off-Target Split Control (Hex / Orchid / Bloodthorn on nearby enemy saver or counter-initiator!)
	if H.try_off_target_control(ctx) then return end

	-- 7F. Max-Damage Curved Pro Illusory Orb (full 100° Curveball arc through target for MAX damage + clean flank Jaunt!)
	if (not state.poke_no_coil) and (not state.orb) and ctx.use_orb and ctx.ok_orb and ctx.dist <= 1250 then
		if H.combo_cast_pro_orb(ctx, false) then return end
	end

	-- 7G. Full Remaining Burst Items & Offensive Neutrals (Dagon synced to Ethereal, Gleipnir/Atos, Vessel, Halberd, Fallen Sky, safe Meteor Hammer)
	local safe_for_hammer = (not state.poke_no_coil) and (ctx.closest_enemy_d > 480) and (ctx.hard_rem >= 1.2 or ctx.tr.is_coiled)
	if H.combo_cast_item_pass(ctx, false, safe_for_hammer) then return end
	if H.run_auto_coil_break(ctx.me, ctx.now) then return end

	-- 7H. Safe Flank Refresher -> Jump to safe flank (Jaunt / Blink) before Refresher unless 2+ enemies are caught in Dream Coil!
	if (not state.poke_no_coil) and (not sit.simple_kill) and ctx.my_hp > ctx.exit_hp then
		local want_ref, ref_ent = H.should_cast_refresher(ctx.me, ctx.target, ctx.tr, ctx.dist, ctx.now, ctx.break_phase)
		if want_ref and ref_ent then
			local coiled_cnt = 0
			for _, htr in pairs(state.enemies) do
				if htr.alive and not htr.dormant and htr.is_coiled and htr.pos and H.dist2d(ctx.mp, htr.pos) <= 1600 then
					coiled_cnt = coiled_cnt + 1
				end
			end
			local need_flank_first = (ui.flank_refresher and ui.flank_refresher:Get())
				and (coiled_cnt < 2)
				and (ctx.closest_enemy_d < 620 or ctx.incoming_threat)
			if need_flank_first then
				if ctx.use_jaunt and ctx.ok_jaunt and state.orb and (not state.orb.is_manual)
					and ctx.orb_to_enemy >= 480 and ctx.orb_dist >= 280 then
					local sent_j, ent_j = H.cast_order(ctx.me, "jaunt", nil, nil, true)
					if sent_j then
						state.refresher_after_flank_until = ctx.now + 1.5
						H.begin_pending_cast(ctx.me, "jaunt", ent_j, nil, nil, ctx.now, false)
						H.dbg("Flank Refresher: Jaunting to safe flank before Refresher!")
						return
					end
				elseif ctx.ok_blink then
					if H.combo_cast_reposition_blink(ctx, false, false) then
						state.refresher_after_flank_until = ctx.now + 1.5
						H.dbg("Flank Refresher: Blinking to safe flank before Refresher!")
						return
					end
				end
			end
			local sent, sent_ent = H.cast_order(ctx.me, "refresher", nil, nil, true)
			if sent then
				state.combo_engaged = false
				state.safe_casts = 0
				state.safe_used = {}
				state.refresher_after_flank_until = 0
				H.begin_pending_cast(ctx.me, "refresher", sent_ent, nil, nil, ctx.now, false)
				H.dbg(coiled_cnt >= 2 and "Combo: In-Place Refresher (2+ Coiled)!" or "Combo: Refresher Round 2!")
				return
			end
		end
	end

	-- 7H-2. Post-Burst Flank Blink fallback (prefer Blink over 2.5s self-cyclone when safe & ready!)
	if (not state.poke_no_coil) and use_auto_repop and (not ctx.ok_rift) and (not state.orb) and ctx.ok_blink
		and (not H.combo_dagon_waiting(ctx)) and not H.is_phased(ctx.me)
		and (((not ctx.target_locked) and ctx.closest_enemy_d <= 540) or (ctx.nearby_enemies >= 2 and ctx.closest_enemy_d <= 650)) then
		if H.combo_cast_reposition_blink(ctx, false, false) then return end
	end

	-- 7H-3. Scepter Coil Phase Shift -> Self Wind Waker / Eul while holding Combo (respects elusive_phase_stall!)
	local ww_ready = use_ww and (H.can_cast_action(ctx.me, "wind_waker", true) or H.can_cast_action(ctx.me, "eul", true))
	local under_threat_ww = ctx.nearby_enemies >= 2 or ctx.incoming_threat or ctx.enemy_attacking_near or (ctx.closest_enemy_d <= 540 and ctx.hard_rem <= 0.25)
	local want_direct_self_ww = (not state.orb) and (not ctx.ok_blink) and ww_ready and ctx.scepter_coil_active and under_threat_ww
	if want_direct_self_ww and (not H.combo_dagon_waiting(ctx)) and not H.is_phased(ctx.me) then
		local phase_not_used = ((state.coil_cast_at or 0) > 0 and (state.auto_scepter_phase_at or 0) < (state.coil_cast_at or 0))
			or ((state.coil_cast_at or 0) == 0 and (ctx.now - (state.auto_scepter_phase_at or 0)) >= 7.0)
		if ui.elusive_phase_stall:Get() and ui.combo_abilities:Get(K.SPELLS.phase.menu) and phase_not_used then
			local ok_p, phase = H.can_cast_action(ctx.me, "phase", false)
			if ok_p and phase then
				local sent_p, ent_p = H.cast_order(ctx.me, "phase", nil, nil, true)
				if sent_p then
					state.auto_scepter_phase_at = ctx.now
					H.begin_pending_cast(ctx.me, "phase", ent_p, nil, nil, ctx.now, false)
					H.dbg("Combo: Scepter Coil -> Phase Shift (then Wind Waker / Eul)!")
					return
				end
			end
		end
		local ok_c, cid = H.cast_self_cyclone(ctx.me, ctx.mp, ctx.now, false)
		if ok_c then
			state.ww_after_jaunt_until = 0
			state.safe_casts = 0
			state.safe_used = {}
			H.dbg("Combo: Scepter Coil -> Self " .. tostring(cid) .. " (no Orb/Blink)")
			return
		end
	end

	-- Reset per-rotation safe_used cleanly once core spells are on real cooldown
	if (state.safe_casts or 0) > 0 and (not ctx.ok_rift) and (not ctx.ok_coil) then
		state.safe_used = {}
		state.safe_casts = 0
	end

	-- 8. Poke Combo Exit OR Continuous Pro Hit-and-Kite
	if state.poke_no_coil and state.orb then
		if H.poke_exit_step(ctx) then return end
	end
	H.control_units(ctx.me, ctx.target, ctx.now)
	H.try_attack_or_move(ctx.me, ctx.target, ctx.tr, ctx.now, ctx.break_phase, false)
end

function H.poke_exit_step(ctx)
	if not ctx or not state.orb then return false end
	local ping = H.ping()
	local cutoff = 0.35 + ping
	local at_cutoff = (ctx.orb_rem or H.orb_remaining_time(ctx.now)) <= cutoff
	if at_cutoff then
		return H.poke_try_dispel_and_jaunt(ctx.me, ctx.mp, ctx.now)
	end
	if H.is_eblade_in_flight(ctx.target, ctx.now) then
		return false
	end
	local imp_eta, has_thr = H.escape_imminent_threat_eta(ctx.me, ctx.mp, ctx.now)
	local threat_now = has_thr or ctx.incoming_threat or ctx.enemy_attacking_near or imp_eta <= (0.28 + ping)
	if threat_now and (ctx.orb_rem or H.orb_remaining_time(ctx.now)) > (0.53 + ping) and not H.is_phased(ctx.me) then
		local ok_ph, ph_ent = H.can_cast_action(ctx.me, "phase", false)
		if ok_ph and ph_ent then
			local sent_ph, ent_ph = H.cast_order(ctx.me, "phase", nil, nil, true)
			if sent_ph then
				state.dodge_phase_until = ctx.now + 0.16
				state.poke_exit_phase = true
				H.begin_pending_cast(ctx.me, "phase", ent_ph, nil, nil, ctx.now, false)
				H.dbg("Poke Combo: Threat -> Phase Shift -> Jaunt!")
				return true
			end
		end
	end
	return H.poke_try_dispel_and_jaunt(ctx.me, ctx.mp, ctx.now)
end

function H.poke_try_dispel_and_jaunt(me, mp, now)
	local silenced = NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED)
	local rooted = H.is_rooted_or_leashed(me)
	local dispelled = false
	if (silenced or rooted) and mp then
		local ok_m, ent_m = H.can_cast_action(me, "manta", false)
		if ok_m and ent_m and H.cast_order(me, "manta", nil, mp, true) then
			dispelled = true
			H.dbg("Poke Combo: Manta dispel before Jaunt!")
		end
		local ok_l, ent_l = H.can_cast_action(me, "lotus", false)
		if ok_l and ent_l and H.cast_order(me, "lotus", me, mp, true) then
			dispelled = true
			H.dbg("Poke Combo: Lotus dispel before Jaunt!")
		end
	end
	local ok_j, j_ent = H.can_cast_action(me, "jaunt", true)
	if ok_j and j_ent then
		local sent, sent_ent = H.cast_order(me, "jaunt", nil, nil, true)
		if sent then
			state.poke_exit_phase = false
			state.safe_casts = 0
			state.safe_used = {}
			H.begin_pending_cast(me, "jaunt", sent_ent, nil, nil, now, false)
			H.dbg("Poke Combo: Ethereal Jaunt out!")
			return true
		end
	end
	return dispelled
end

-- ============================================================================
-- Main Combo Entrypoint
-- ============================================================================
function H.run_combo(me, target, now)
	-- 0. Poke Combo Hard Orb Timer Cutoff (~0.35s + ping): abort waits & EBlade flight and Jaunt out immediately!
	if state.poke_no_coil and state.orb and H.orb_remaining_time(now) <= (0.35 + H.ping()) then
		if state.pending_cast and state.pending_cast.id ~= "jaunt" then
			state.pending_cast = nil
		end
		state.pending_linken = nil
		local mp_c = Entity.GetAbsOrigin(me)
		if mp_c and H.poke_try_dispel_and_jaunt(me, mp_c, now) then
			return
		end
	end
	-- 1. Target-switch cleanup
	if target ~= state.combo_last_target then
		state.combo_engaged = false
		state.safe_casts = 0
		state.safe_used = {}
		state.sit_cache = nil
		state.pending_cast = nil
		state.pending_linken = nil
		state.combo_last_target = target
	end

	-- 2. Wait for in-flight cast animation / Linken breaker
	if H.tick_pending_cast(me, now) then return end

	-- 3. Self Wind Waker / Eul glide (FIXED: detects modifier_eul_cyclone + item_wind_waker so Puck ALWAYS glides to safe flank!)
	if H.is_self_cycloned(me) then
		local cyc_rem = H.self_cyclone_remaining(me)
		if H.has_wind_waker_cyclone(me)
			and cyc_rem > 0.10 and now - state.last_move_at >= 0.10 and H.queue_len() < 2 then
			local mp = Entity.GetAbsOrigin(me)
			if mp then
				local tr = target and state.enemies[target] or nil
				local tp = (target and tr) and H.target_pos(target, tr) or nil
				local glide_pos
				local exit_hp_g = ui.elusive_exit_hp:Get() or 25
				if (exit_hp_g > 0 and H.hp_pct(me) <= exit_hp_g) or not tp then
					glide_pos = H.get_escape_target_pos(me)
				else
					local coiled_tgt = (tr and tr.is_coiled == true)
						or ((state.coil_cast_at or 0) > 0 and (now - state.coil_cast_at) <= 5.6 and state.coil_cast_pos and H.dist2d(state.coil_cast_pos, tp) <= 640)
					glide_pos = H.combo_safe_flank_pos(me, mp, tp, H.get_escape_target_pos(me), coiled_tgt and 500 or 760, target)
				end
				if glide_pos then
					NPC.MoveTo(me, glide_pos, false, false, false, false, K.ORDER_ID, false)
					state.last_move_at = now
				end
			end
		end
		return
	end

	-- 4. Do not interrupt channeling (e.g. Meteor Hammer) or hard-disabled hero
	if H.is_hero_channelling(me) or H.is_hard_disabled(me, H.is_phased(me)) then
		return
	end

	-- 5. Active Phase Shift controller (holds during active dodge Phase Shift, chains Scepter Coil -> Wind Waker/Eul at phase end)
	if state.poke_no_coil and state.poke_exit_phase and state.orb and H.is_phased(me) then
		if (state.dodge_phase_until or 0) <= now or H.orb_remaining_time(now) <= (0.35 + H.ping()) then
			local mp_j = Entity.GetAbsOrigin(me)
			if mp_j and H.poke_try_dispel_and_jaunt(me, mp_j, now) then
				return
			end
		end
		return
	end
	local phase_handled, break_phase = H.combo_handle_phase(me, target, now)
	if phase_handled then
		if ui.elusive_use_windwaker:Get() and H.is_phased(me) and H.phase_remaining(me) <= (0.18 + H.ping())
			and H.is_scepter_coil_live(me, now) then
			local mp_p = Entity.GetAbsOrigin(me)
			if mp_p then
				local ok_c, cid = H.cast_self_cyclone(me, mp_p, now, false)
				if ok_c then
					state.ww_after_jaunt_until = 0
					state.safe_casts = 0
					state.safe_used = {}
					H.dbg("Combo: Scepter Coil Phase Shift -> Self " .. tostring(cid) .. "!")
				end
			end
		end
		return
	end

	-- 5B. IMMEDIATE Post-Jaunt Wind Waker / Eul in Main Combo (fires the exact frame Ethereal Jaunt lands!)
	if ui.elusive_use_windwaker:Get() and (state.ww_after_jaunt_until or 0) > now and (not state.orb) and not H.is_phased(me) then
		local mp_j = Entity.GetAbsOrigin(me)
		local ok_c, cid, cwhy = false, nil, nil
		if mp_j then
			ok_c, cid, cwhy = H.cast_self_cyclone(me, mp_j, now, false)
		end
		if ok_c then
			state.ww_after_jaunt_until = 0
			state.safe_casts = 0
			state.safe_used = {}
			H.dbg("Combo: Post-Jaunt -> INSTANT Self " .. tostring(cid) .. "!")
			return
		end
		if cwhy == "blocked_setup" or not (H.can_cast_action(me, "wind_waker", true) or H.can_cast_action(me, "eul", true)) then
			state.ww_after_jaunt_until = 0
		end
	end

	-- 5C. IMMEDIATE Flank Refresher right after landing on safe flank (allows brief fog & <=1950u refreshed Blink+Coil range!)
	if (state.refresher_after_flank_until or 0) > now and not H.is_phased(me) then
		local tr_r = target and state.enemies[target] or nil
		local tp_r = (target and tr_r) and H.target_pos(target, tr_r) or nil
		local mp_r = Entity.GetAbsOrigin(me)
		local d_r = (mp_r and tp_r) and H.dist2d(mp_r, tp_r) or math.huge
		local ok_ref, ref_ent = H.can_cast_action(me, "refresher", false)
		local ref_cost = (ref_ent and Ability.GetManaCost(ref_ent)) or 325
		if ref_cost <= 0 and ref_ent and Ability.GetName(ref_ent) ~= "item_refresher_shard" then ref_cost = 325 end
		local can_afford = NPC.GetMana(me) >= (ref_cost + 200)
		local fog_lim = math.max(0.6, ui.fog_combo_time:Get() or 0)
		local fog_ok = tr_r ~= nil and ((not tr_r.dormant) or ((now - (tr_r.last_seen or 0)) <= fog_lim))
		local hard_abort = (not ok_ref) or (not ref_ent) or (not can_afford)
			or (tr_r ~= nil and not tr_r.alive)
			or (tr_r ~= nil and not tr_r.dormant and Entity.GetHealth(target) <= 260)
			or (tr_r ~= nil and not fog_ok)
			or (tp_r ~= nil and d_r > 1950)
		if hard_abort then
			state.refresher_after_flank_until = 0
			H.dbg(string.format("Flank Refresher: cancelled (ok=%s mana=%s fog=%s d=%.0f)", tostring(ok_ref), tostring(can_afford), tostring(fog_ok), d_r < 99999 and d_r or -1))
		elseif target and tr_r and fog_ok and d_r <= 1950 then
			local sent_r, ent_r = H.cast_order(me, "refresher", nil, nil, true)
			if sent_r then
				state.refresher_after_flank_until = 0
				state.combo_engaged = false
				state.safe_casts = 0
				state.safe_used = {}
				H.begin_pending_cast(me, "refresher", ent_r, nil, nil, now, false)
				H.dbg("Flank Refresher: Popped Refresher from safe flank -> Round 2!")
				return
			end
		end
	end

	-- 6. Defensive Self-Items & Neutral Saves
	if H.try_self_items(me, now, break_phase, true) then return end
	if H.try_neutral_saves(me, true, now, break_phase) then return end

	-- 7. No valid live target -> check Aegis / Reincarnation Re-Engage Timer before idling!
	local tr = target and state.enemies[target] or nil
	local tp = (target and tr) and H.target_pos(target, tr) or nil
	if not target or not tr or not tp then
		if state.poke_no_coil and state.orb and state.combo_engaged then
			local mp_e = Entity.GetAbsOrigin(me)
			if mp_e and H.poke_try_dispel_and_jaunt(me, mp_e, now) then return end
		end
		if H.handle_reincarnation_window(me, now, false) then return end
		H.try_attack_or_move(me, nil, nil, now, break_phase, false)
		return
	end

	-- 7B. Frame-0 Aegis / Reincarnation Coil/Rift even when another live enemy is nearby!
	if H.handle_reincarnation_window(me, now, true) then return end

	-- 8. Build unified live combat context & run Unified Pro Combo!
	local ctx = H.combo_build_ctx(me, target, now, break_phase)
	if not ctx or not ctx.mp then return end
	H.run_combo_pro(ctx)
end

-- ============================================================================
-- Best Dream Coil Finder & Auto Dream Coil
-- ============================================================================
function H.compute_best_coil(me, allow_blink, now, force_now, use_cursor)
	local coil = H.get_action_entity(me, "coil")
	if not coil or Ability.GetLevel(coil) <= 0 then
		state.best_coil = nil
		return nil
	end
	local t_now = now or H.now()
	if (not force_now) then
		local need_vis = ui.vis_enable:Get() and ui.vis_coil_best:Get()
		if (not ui.auto_coil:Get()) and (not need_vis) then
			state.best_coil = nil
			return nil
		end
		if (Ability.GetCooldown(coil) or 0) > 1.5 then
			state.best_coil = nil
			return nil
		end
		if state.best_coil_at and t_now >= state.best_coil_at and (t_now - state.best_coil_at) < 0.08 then
			return state.best_coil
		end
	end
	state.best_coil_at = t_now

	local mp = Entity.GetAbsOrigin(me)
	if not mp then state.best_coil = nil; return nil end
	local c_range, c_rad = H.get_coil_stats(me, coil)
	local use_b = (allow_blink == nil) and ui.auto_coil_blink:Get() or allow_blink
	local ok_b, blink = H.can_cast_action(me, "blink", true)
	local extra_r = (use_b and ok_b and blink and not H.is_rooted_or_leashed(me))
		and math.max(0, H.spell_cast_range(me, blink, K.ITEMS.blink, "blink") - 75) or 0
	local total_r = (extra_r > 0) and (math.max(120, c_range - 35) + extra_r) or c_range

	local valid = {}
	local bkb_pierce = H.has_coil_bkb_pierce(me)
	local scan_r = (extra_r > 0) and (total_r + 35) or (total_r + math.max(120, c_rad - 10))
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and not tr.invuln and not tr.out_of_game
			and H.is_real_enemy_hero(h)
			and tr.pos and H.dist2d(mp, tr.pos) <= scan_r
			and (not tr.immune or bkb_pierce) then
			valid[#valid + 1] = h
		end
	end
	if #valid == 0 then
		state.best_coil = nil
		return nil
	end

	local must_target = nil
	local anchor_pos = nil
	if use_cursor then
		local cursor = Input.GetWorldCursorPos()
		if cursor then
			anchor_pos = cursor
			local unsafe_tgt = ui.target_unsafe and ui.target_unsafe:Get()
			local search_r = unsafe_tgt and 99999 or math.max(950, (ui.target_radius and ui.target_radius:Get()) or 1200)
			local best_cur_score, best_cur_raw = math.huge, math.huge
			for i = 1, #valid do
				local h = valid[i]
				local tr = state.enemies[h]
				local hp = tr and H.target_pos(h, tr) or nil
				if hp then
					local d_cur = H.dist2d(cursor, hp)
					local sc = d_cur * (NPC.IsIllusion(h) and 1.0 or 0.85)
					if sc < best_cur_score then
						best_cur_score = sc
						best_cur_raw = d_cur
						must_target = h
					end
				end
			end
			if (not unsafe_tgt) and best_cur_raw > search_r then
				state.best_coil = nil
				return nil
			end
		end
	end

	local best = H.find_best_aoe_point(mp, total_r, c_rad, valid, must_target, 0.12 + H.ping(), t_now, anchor_pos)
	if best then
		best.needs_blink = (best.dist > c_range - 15)
		best.c_range = c_range
		best.c_rad = c_rad
		best.primary_target = must_target
	end
	state.best_coil = best
	return best
end

function H.has_scepter(me)
	return (NPC.HasScepter and NPC.HasScepter(me))
		or NPC.HasModifier(me, "modifier_item_ultimate_scepter")
		or NPC.HasModifier(me, "modifier_item_ultimate_scepter_consumed")
		or (NPC.GetItem(me, "item_ultimate_scepter", true) ~= nil)
end

function H.assess_coil_threats(me, check_pos, aoe_r)
	local info = {
		spiked_carapace = false,
		spiked_carapace_ready = false,
		blade_mail = false,
		blade_mail_ready = false,
		reflect_rem = 0,
		bkb = false,
		bkb_active = false,
		instant = false,
		instant_now = false,
		counter = false,
		counter_active = false,
		forced_move = false,
		forced_now = false,
		reflect_units = {},
		zones = {},
	}
	local now = H.now()
	local chk = check_pos or Entity.GetAbsOrigin(me)
	local rad = aoe_r or 700
	local coil_pos = (state.coil_cast_pos and (now - (state.coil_cast_at or 0)) <= 6.5) and state.coil_cast_pos or nil

	if me and (NPC.HasModifier(me, "modifier_disruptor_static_storm")
		or NPC.HasModifier(me, "modifier_disruptor_kinetic_field")
		or NPC.HasModifier(me, "modifier_enigma_black_hole_pull")
		or NPC.HasModifier(me, "modifier_faceless_void_chronosphere_freeze")
		or NPC.HasModifier(me, "modifier_disruptor_glimpse")) then
		info.counter_active = true
		info.counter = true
	end
	if me and (NPC.HasModifier(me, "modifier_riki_smoke_screen")
		or NPC.HasModifier(me, "modifier_night_stalker_crippling_fear")
		or NPC.HasModifier(me, "modifier_night_stalker_crippling_fear_aura")) then
		info.instant = true
		info.instant_now = true
	end
	if me and chk then
		for _, pd in pairs(state.particle_dodges or {}) do
			if pd.pos and H.dist2d(chk, pd.pos) <= ((pd.radius or 280) + 140) and (pd.hit_time or 0) >= (now - 0.15) then
				info.counter_active = true
				info.counter = true
				info.zones[#info.zones + 1] = { pos = pd.pos, r = (pd.radius or 300) + 140, w = 280 }
			end
		end
		for _, di in pairs(state.delayed_impacts or {}) do
			if di.pos and H.dist2d(chk, di.pos) <= ((di.r or 300) + 120) and (di.hit_time or 0) >= (now - 0.15) then
				info.counter_active = true
				info.counter = true
				info.zones[#info.zones + 1] = { pos = di.pos, r = (di.r or 300) + 120, w = 260 }
			end
		end
	end

	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos and H.is_real_enemy_hero(h) then
			local d_chk = chk and H.dist2d(chk, tr.pos) or 9999
			local in_aoe = (chk and d_chk <= (rad + 35)) or (coil_pos and H.dist2d(coil_pos, tr.pos) <= 560) or (tr.is_coiled == true)
			local sc_mod = NPC.GetModifier and NPC.GetModifier(h, "modifier_nyx_assassin_spiked_carapace") or nil
			if in_aoe and (sc_mod ~= nil or NPC.HasModifier(h, "modifier_nyx_assassin_spiked_carapace")) then
				info.spiked_carapace = true
				local r_rem = (sc_mod and Modifier.GetDieTime) and math.max(0, (Modifier.GetDieTime(sc_mod) or 0) - now) or 1.5
				if r_rem > info.reflect_rem then info.reflect_rem = r_rem end
				info.reflect_units[#info.reflect_units + 1] = { pos = tr.pos, r = 420 }
				info.zones[#info.zones + 1] = { pos = tr.pos, r = 520, w = 270 }
			end
			if d_chk <= 1150 or in_aoe then
				local bm_mod = NPC.GetModifier and NPC.GetModifier(h, "modifier_item_blade_mail_reflect") or nil
				if bm_mod ~= nil or NPC.HasModifier(h, "modifier_item_blade_mail_reflect") then
					info.blade_mail = true
					local b_rem = (bm_mod and Modifier.GetDieTime) and math.max(0, (Modifier.GetDieTime(bm_mod) or 0) - now) or 2.0
					if b_rem > info.reflect_rem then info.reflect_rem = b_rem end
					info.reflect_units[#info.reflect_units + 1] = { pos = tr.pos, r = 420 }
					info.zones[#info.zones + 1] = { pos = tr.pos, r = 540, w = 280 }
				end
			end
			if d_chk <= 1150 or (tr.is_coiled == true) then
				if tr.immune or NPC.HasModifier(h, "modifier_black_king_bar_immune")
					or NPC.HasModifier(h, "modifier_minotaur_horn")
					or NPC.HasModifier(h, "modifier_life_stealer_rage")
					or NPC.HasModifier(h, "modifier_juggernaut_blade_fury")
					or NPC.HasModifier(h, "modifier_abaddon_borrowed_time") then
					info.bkb = true
					info.bkb_active = true
					info.zones[#info.zones + 1] = { pos = tr.pos, r = 600, w = 260 }
				end
				if NPC.HasModifier(h, "modifier_night_stalker_crippling_fear_aura")
					or NPC.HasModifier(h, "modifier_riki_smoke_screen") then
					info.instant = true
					if d_chk <= 540 then info.instant_now = true end
					info.zones[#info.zones + 1] = { pos = tr.pos, r = 520, w = 270 }
				end

				local mana = NPC.GetMana(h) or 0
				local can_cast_items = (not tr.stunned) and (not tr.is_hex)
				local can_cast_spells = can_cast_items and (not tr.silenced)

				-- Items like BKB and Blade Mail work or remain dangerous even if Waning Rift silenced the enemy
				if can_cast_items or in_aoe then
					for _, iname in ipairs({ "item_sheepstick", "item_orchid", "item_bloodthorn", "item_black_king_bar", "item_minotaur_horn", "item_blade_mail", "item_cyclone", "item_wind_waker" }) do
						local it = NPC.GetItem(h, iname, true)
						if it and (Ability.GetCooldown(it) or 0) <= 0.6 and mana >= (Ability.GetManaCost(it) or 0) then
							if iname == "item_blade_mail" then
								if in_aoe or d_chk <= 950 then info.blade_mail_ready = true end
							elseif iname == "item_black_king_bar" or iname == "item_minotaur_horn" then
								info.bkb = true
								info.zones[#info.zones + 1] = { pos = tr.pos, r = 540, w = 210 }
							elseif (iname == "item_cyclone" or iname == "item_wind_waker") and can_cast_items then
								if d_chk <= 900 and NPC.GetAbility(h, "nevermore_requiem") then
									info.counter = true
									info.zones[#info.zones + 1] = { pos = tr.pos, r = 680, w = 240 }
								end
							elseif can_cast_items then
								local spec = K.COIL_THREAT_SPELLS[iname]
								if spec then
									info.instant = true
									if d_chk <= (spec.r + 110) then info.instant_now = true end
									info.zones[#info.zones + 1] = { pos = tr.pos, r = spec.r, w = spec.w }
								end
							end
						end
					end
				end

				local is_sf = false
				for idx = 0, 8 do
					local ab = NPC.GetAbilityByIndex(h, idx)
					if ab and (Ability.GetLevel(ab) or 0) > 0 then
						local aname = Ability.GetName(ab) or ""
						if aname == "nevermore_requiem" then is_sf = true end
						local in_cast = (Ability.IsInAbilityPhase and Ability.IsInAbilityPhase(ab))
							or (Ability.IsChannelling and Ability.IsChannelling(ab))
						local ab_ready = (Ability.GetCooldown(ab) or 0) <= 0.6 and mana >= (Ability.GetManaCost(ab) or 0)
						-- Abaddon Borrowed Time auto-procs through stun/silence!
						local force_check = (aname == "abaddon_borrowed_time" and (Ability.GetCooldown(ab) or 0) <= 0.6)
						if in_cast or ((can_cast_spells or force_check) and ab_ready) then
							if aname == "nyx_assassin_spiked_carapace" and in_aoe then
								info.spiked_carapace_ready = true
							end
							local spec = K.COIL_THREAT_SPELLS[aname]
							if spec then
								if spec.kind == "instant" then
									info.instant = true
									if can_cast_spells and d_chk <= (spec.r + 120) then info.instant_now = true end
									if aname == "rubick_telekinesis" then
										info.forced_move = true
										if can_cast_spells and d_chk <= (spec.r + 100) then info.forced_now = true end
									end
								elseif spec.kind == "bkb" then
									info.bkb = true
								elseif spec.kind == "counter" then
									info.counter = true
									if in_cast and d_chk <= (spec.r + 120) then info.counter_active = true end
								elseif spec.kind == "forced" then
									info.forced_move = true
									if (can_cast_spells or in_cast) and d_chk <= (spec.r + 110) then info.forced_now = true end
								end
								info.zones[#info.zones + 1] = { pos = tr.pos, r = spec.r, w = spec.w }
							end
						end
					end
				end
				if is_sf and d_chk <= 720 and can_cast_items then
					local eul_sf = NPC.GetItem(h, "item_cyclone", true) or NPC.GetItem(h, "item_wind_waker", true)
					if eul_sf and (Ability.GetCooldown(eul_sf) or 0) <= 1.2 then
						info.counter = true
						info.zones[#info.zones + 1] = { pos = tr.pos, r = 680, w = 230 }
					end
				end
			end
		end
	end
	return info
end

function H.score_coil_threat_zones(pt, zones)
	if not pt or not zones or #zones == 0 then return 0 end
	local pen = 0
	for i = 1, #zones do
		local z = zones[i]
		if z.pos then
			local d = H.dist2d(pt, z.pos)
			if d < z.r then
				pen = pen + z.w + (z.r - d) * 0.45
			end
		end
	end
	return pen
end

function H.find_safe_coil_blink_pos(me, mp, best, b_range, now)
	if not mp or not best or not best.pos then return nil end
	H.refresh_pos_hazards(me, mp, now)
	local coil_pos = best.pos
	local esc_pos = H.get_escape_target_pos(me)
	local max_b = b_range - 16
	local reach_r = math.max(120, (best.c_range or 750) - 30)
	if best.dist > (max_b + reach_r) then return nil end
	local outer_r1 = math.max(120, reach_r - 12)
	local outer_r2 = math.max(120, reach_r - 70)
	local min_rim = math.max(120, reach_r - 130)
	local base_ang = H.atan2(mp.y - coil_pos.y, mp.x - coil_pos.x)
	local best_pt, best_sc = nil, -1e9
	local opts = { use_hg_fog = true, use_triangle = false, anti_cluster = true }

	local function eval_arc(ang_offs)
		for _, ring_off in ipairs({ outer_r1, outer_r2 }) do
			for i = 1, #ang_offs do
				local ang = base_ang + ang_offs[i]
				local cx = coil_pos.x + math.cos(ang) * ring_off
				local cy = coil_pos.y + math.sin(ang) * ring_off
				local cz = H.ground_z(cx, cy, coil_pos.z)
				local raw = Vector(cx, cy, cz)
				if H.dist2d(mp, raw) <= max_b then
					local cand = H.find_traversable_near(mp, raw, max_b)
					if cand then
						local dm = H.dist2d(mp, cand)
						local dc = H.dist2d(cand, coil_pos)
						if dm <= max_b and dc <= reach_r and dc >= min_rim then
							local sc = H.score_position(me, cand, best.primary_target, coil_pos, esc_pos, now, opts)
							-- Prefer closest safe outer cast-range rim; HG/trees alone never pull Puck far sideways, only real hazards (tower/AoE/cluster) do
							sc = sc + dc * 0.55 - dm * 0.85
							if sc > best_sc then
								best_sc = sc
								best_pt = cand
							end
						end
					end
				end
			end
		end
	end

	-- 1. Puck-side outer rim arc (+-80 deg around approach axis)
	eval_arc({ 0, 0.32, -0.32, 0.65, -0.65, 1.00, -1.00, 1.38, -1.38 })
	-- 2. Only widen to flanks (+-130 deg) if all near outer rim candidates hit severe tower/AoE/cluster hazards
	if (not best_pt) or best_sc < -350 then
		eval_arc({ 1.80, -1.80, 2.25, -2.25 })
	end
	if best_pt then return best_pt end
	local edge_d = math.max(0, math.min(best.dist - outer_r1, max_b))
	local fb = H.find_traversable_near(mp, H.extend2d(mp, coil_pos, edge_d, H.get_forward(me)), max_b)
	if fb and H.dist2d(fb, coil_pos) <= reach_r then return fb end
	return nil
end

function H.find_safe_coil_rift_pos(me, mp, coil_pos, d_aim, r_dist, r_rad, target, now)
	if not mp or not coil_pos then return nil end
	H.refresh_pos_hazards(me, mp, now)
	local esc_pos = H.get_escape_target_pos(me)
	local hit_r = r_rad - 30
	local max_hop = math.max(50, r_dist - 10)
	local ax, ay, al = H.norm2d(mp.x - coil_pos.x, mp.y - coil_pos.y)
	if al < 1 then ax, ay = 1, 0 end
	local min_safe_r = math.max(190, math.min(d_aim - 20, hit_r - 75))
	local opts = { use_hg_fog = true, use_triangle = false, anti_cluster = true, ignore_target_threat = false }
	local best_pt, best_sc = nil, -1e9

	local function eval_cand(raw)
		if H.dist2d(raw, coil_pos) > (hit_r + 85) then return end
		local cand = H.find_traversable_near(mp, raw, r_dist - 5)
		if cand and H.dist2d(mp, cand) <= (r_dist - 3) then
			local dc = H.dist2d(cand, coil_pos)
			if dc <= hit_r and dc >= min_safe_r then
				local sc = H.score_position(me, cand, target, coil_pos, esc_pos, now, opts) + dc * 0.85
				if sc > best_sc then
					best_sc = sc
					best_pt = cand
				end
			end
		end
	end

	-- Strict outward Back-Hop half-circle (NEVER inward toward Coil center!)
	for _, ang in ipairs({ 0, 0.45, -0.45, 0.90, -0.90, 1.35, -1.35 }) do
		local ca, sa = math.cos(ang), math.sin(ang)
		local rx, ry = ax * ca - ay * sa, ax * sa + ay * ca
		for _, frac in ipairs({ 1.0, 0.65, 0.35 }) do
			eval_cand(Vector(mp.x + rx * (max_hop * frac), mp.y + ry * (max_hop * frac), mp.z))
		end
	end

	if d_aim <= hit_r then
		return best_pt or mp
	end

	-- When Blink already placed Puck safely outside Rift AoE, only clip the outer rim if landing stays safe
	local edge_r = math.max(min_safe_r, hit_r - 22)
	for _, off in ipairs({ 0, 0.45, -0.45, 0.90, -0.90 }) do
		local ca, sa = math.cos(off), math.sin(off)
		local rx, ry = ax * ca - ay * sa, ax * sa + ay * ca
		eval_cand(Vector(coil_pos.x + rx * edge_r, coil_pos.y + ry * edge_r, coil_pos.z))
	end
	if best_pt and best_sc >= -250 then
		return best_pt
	end
	return nil
end

function H.execute_best_coil(me, min_enemies, allow_blink, allow_rift, now, use_cursor)
	if H.tick_pending_cast(me, now) then return true end
	if H.is_phased(me) and (state.dodge_phase_until or 0) > now then return false end
	local ok_c, coil = H.can_cast_action(me, "coil", true)
	if not ok_c or not coil then return false end

	local best = H.compute_best_coil(me, allow_blink, now, use_cursor == true, use_cursor == true)
	if not best or best.count < min_enemies then return false end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local is_auto = (state.in_auto_coil_exec == true)
	if best.needs_blink then
		local ok_b, blink = H.can_cast_action(me, "blink", true)
		if not allow_blink or not ok_b or not blink or H.is_rooted_or_leashed(me) then
			return false
		end
		if is_auto and ui.auto_coil_need_escape and ui.auto_coil_need_escape:Get() then
			local ok_o = H.can_cast_action(me, "orb", true)
			local ok_p = H.can_cast_action(me, "phase", false)
			if (not ok_o) and (not ok_p) then
				return false
			end
		end
		local b_range = H.spell_cast_range(me, blink, K.ITEMS.blink, "blink") - 25
		local blink_pt
		if is_auto and ui.auto_coil_safe_blink and ui.auto_coil_safe_blink:Get() then
			blink_pt = H.find_safe_coil_blink_pos(me, mp, best, b_range, now)
		else
			blink_pt = H.find_traversable_near(mp, H.extend2d(mp, best.pos, math.min(best.dist, b_range)), b_range + 10)
		end
		if not blink_pt then return false end
		if ui.auto_coil_block:Get() then state.block_orders_until = now + 0.35 end
		local sent, sent_ent, used_pos = H.cast_order(me, "blink", nil, blink_pt, true)
		if sent then
			if best.primary_target then
				state.locked_target = best.primary_target
				state.preview_target = best.primary_target
			end
			state.auto_coil_pending_until = now + 0.45
			H.begin_pending_cast(me, "blink", sent_ent, nil, used_pos, now, true)
			H.dbg("Best Coil: Blink for x" .. best.count)
			return true
		end
		return false
	end

	state.auto_coil_pending_until = 0
	if ui.auto_coil_block:Get() then state.block_orders_until = now + 0.30 end
	local sent, sent_ent, used_pos = H.cast_order(me, "coil", nil, best.pos, true)
	if sent then
		if best.primary_target then
			state.locked_target = best.primary_target
			state.preview_target = best.primary_target
		end
		state.coil_cast_pos = H.copy_vec(used_pos or best.pos)
		state.coil_cast_at = now
		state.coil_combo_cast_at = now
		if is_auto and ui.auto_coil_auto_escape and ui.auto_coil_auto_escape:Get() then
			state.auto_coil_escape_until = now + 4.5
		end
		H.begin_pending_cast(me, "coil", sent_ent, nil, used_pos, now, true)
		H.dbg("Best Coil: Dream Coil x" .. best.count)
		if allow_rift then
			local ok_r, rift = H.can_cast_action(me, "rift", true)
			if ok_r and rift then
				local r_dist, r_rad = H.get_rift_stats(me, rift)
				local rooted_me = H.is_rooted_or_leashed(me)
				local max_r = rooted_me and (r_rad - 25) or (r_dist + r_rad - 30)
				if best.dist <= max_r then
					local r_pt
					if rooted_me then
						r_pt = mp
					elseif is_auto and ui.auto_coil_safe_rift and ui.auto_coil_safe_rift:Get() then
						r_pt = H.find_safe_coil_rift_pos(me, mp, best.pos, best.dist, r_dist, r_rad, best.primary_target, now)
					else
						r_pt = H.find_traversable_near(mp, H.extend2d(mp, best.pos, math.min(best.dist, r_dist - 10)), r_dist)
					end
					if r_pt then
						Ability.CastPosition(rift, r_pt, true, false, false, K.ORDER_ID, false)
					end
				end
			end
		end
		return true
	end
	return false
end

function H.select_coil_followup_target(me, now)
	local mp = Entity.GetAbsOrigin(me)
	local cursor = Input.GetWorldCursorPos()
	local best, best_score = nil, math.huge
	for h, tr in pairs(state.enemies) do
		if tr.is_coiled and H.is_target_valid_for_combo(me, h, now) then
			local hp = H.target_pos(h, tr)
			if hp and mp and H.dist2d(mp, hp) <= 1650 then
				local sc = cursor and H.dist2d(cursor, hp) or H.dist2d(mp, hp)
				if not NPC.IsIllusion(h) then sc = sc * 0.85 end
				if sc < best_score then
					best_score = sc
					best = h
				end
			end
		end
	end
	if best then
		state.locked_target = best
		state.preview_target = best
		return best
	end
	return H.select_target(me, true, now)
end

function H.run_auto_coil(me, now)
	if not ui.auto_coil:Get() then return false end
	local latched = now < (state.auto_coil_pending_until or 0)
	if (not latched) and ui.auto_coil_auto_escape and ui.auto_coil_auto_escape:Get()
		and now < (state.auto_coil_escape_until or 0) and (now - (state.coil_cast_at or 0)) < 2.2 then
		return false
	end
	if (not latched) and H.is_manual_paused(now) then return false end
	if H.is_phased(me) and ui.keep_phase:Get() then return false end
	if (not latched) and H.hp_pct(me) < (ui.auto_coil_hp:Get() or 20) then return false end
	if not H.can_issue_auto_order() then return false end
	local min_e = latched and math.max(1, (ui.auto_coil_min:Get() or 3) - 1) or (ui.auto_coil_min:Get() or 3)
	state.in_auto_coil_exec = true
	local fired = H.execute_best_coil(me, min_e, ui.auto_coil_blink:Get(), ui.auto_coil_rift:Get(), now)
	state.in_auto_coil_exec = false
	if fired then
		H.mark_auto_order_tick()
	end
	return fired
end

function H.cast_coil_escape_orb(me, mp, esc_pos, fwd, now, allow_in_phase, closest_enemy, closest_tp, th)
	local ok_o, orb_ent = H.can_cast_action(me, "orb", allow_in_phase == true)
	if not ok_o or not orb_ent then return false end
	H.refresh_pos_hazards(me, mp, now)

	local base_pt = H.compute_smart_escape_orb_pos(me, mp, esc_pos, closest_enemy, closest_tp)
	local bx, by, bl = H.norm2d(base_pt.x - mp.x, base_pt.y - mp.y)
	if bl < 1 then
		if fwd then
			local fx, fy, fl = H.norm2d(fwd.x, fwd.y)
			if fl > 0.001 then bx, by = fx, fy else bx, by = 1, 0 end
		else
			bx, by = 1, 0
		end
	end

	local my_team = Entity.GetTeamNum(me)
	local enemy_fountain = (my_team == Enum.TeamNum.TEAM_RADIANT) and K.FOUNTAIN_DIRE or K.FOUNTAIN_RADIANT
	local towers = state.pos_towers or {}
	local has_gn = GridNav and type(GridNav.IsTraversable) == "function"
	local zones = (th and th.zones) or {}
	local ref_u = (th and th.reflect_units) or {}
	local angles = { 0, 0.36, -0.36, 0.72, -0.72, 1.08, -1.08, 1.48, -1.48, 2.05, -2.05 }
	local best_dx, best_dy = bx, by
	local best_sc = -1e9

	for i = 1, #angles do
		local a = angles[i]
		local ca, sa = math.cos(a), math.sin(a)
		local dx = bx * ca - by * sa
		local dy = bx * sa + by * ca
		local sc = math.cos(a) * 230
		local mid_p = Vector(mp.x + dx * 650, mp.y + dy * 650, mp.z)
		local far_p = Vector(mp.x + dx * 1150, mp.y + dy * 1150, mp.z)
		local end_p = Vector(mp.x + dx * 1550, mp.y + dy * 1550, mp.z)

		if enemy_fountain and (H.dist2d(end_p, enemy_fountain) <= 1350 or H.dist2d(mid_p, enemy_fountain) <= 1350) then
			sc = sc - 1500
		end
		for ti = 1, #towers do
			if H.dist2d(end_p, towers[ti]) <= 840 then sc = sc - 720 end
			if H.dist2d(far_p, towers[ti]) <= 800 then sc = sc - 420 end
			if H.dist2d(mid_p, towers[ti]) <= 760 then sc = sc - 320 end
		end
		for _, htr in pairs(state.enemies) do
			if htr.alive and not htr.dormant and htr.pos then
				local de = H.dist2d(end_p, htr.pos)
				if de < 680 then sc = sc - (680 - de) * 1.45 end
				local dm = H.dist2d(mid_p, htr.pos)
				if dm < 480 then sc = sc - (480 - dm) * 0.95 end
			end
		end
		-- Avoid all 6 Auto-Coil threat zones along flight path & landing spot (BKB, Counter-init, Forced Move, Instant CC)
		if #zones > 0 then
			sc = sc - H.score_coil_threat_zones(end_p, zones) * 1.35
			sc = sc - H.score_coil_threat_zones(far_p, zones) * 0.90
			sc = sc - H.score_coil_threat_zones(mid_p, zones) * 0.55
		end
		-- Avoid shooting Escape Orb through active Blade Mail / Spiked Carapace heroes
		for ri = 1, #ref_u do
			local ru = ref_u[ri]
			if ru.pos and H.point_to_segment_dist2d(ru.pos, mp, end_p) <= (ru.r or 360) then
				sc = sc - 620
			end
		end
		if has_gn and not GridNav.IsTraversable(mid_p) and GridNav.IsTraversable(end_p) then
			sc = sc + 210
		end
		if sc > best_sc then
			best_sc = sc
			best_dx, best_dy = dx, dy
		end
	end

	local cast_pt = Vector(mp.x + best_dx * 1200, mp.y + best_dy * 1200, H.ground_z(mp.x + best_dx * 1200, mp.y + best_dy * 1200, mp.z))
	local sent, sent_ent, used_pos = H.cast_order(me, "orb", nil, cast_pt, true)
	if sent then
		state.escape_orb_thrown_at = now
		state.combo_orb_thrown_at = 0
		state.wave_clear_orb_thrown_at = 0
		H.begin_pending_cast(me, "orb", sent_ent, nil, used_pos, now, false)
		return true
	end
	return false
end

function H.run_auto_coil_escape(me, now)
	if not ui.auto_coil:Get() or not (ui.auto_coil_auto_escape and ui.auto_coil_auto_escape:Get()) then return false end
	if now >= (state.auto_coil_escape_until or 0) then return false end
	if H.is_hero_channelling(me) or H.tick_pending_cast(me, now) then return false end
	if H.is_hard_disabled(me, H.is_phased(me)) then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end

	if H.is_self_cycloned(me) then
		if H.has_wind_waker_cyclone(me) and (now - state.last_move_at) >= 0.10 and H.queue_len() < 2 then
			NPC.MoveTo(me, H.get_escape_target_pos(me), false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = now
		end
		return true
	end

	if not H.can_issue_auto_order() then return false end

	local closest_enemy, closest_tp, closest_d = nil, nil, math.huge
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos and H.is_real_enemy_hero(h) then
			local d = H.dist2d(mp, tr.pos)
			if d < closest_d then
				closest_d = d
				closest_enemy = h
				closest_tp = tr.pos
			end
		end
	end
	local imminent_eta, has_threat = H.escape_imminent_threat_eta(me, mp, now)
	local th = H.assess_coil_threats(me, mp, 950)
	local bm_scepter = th.blade_mail and H.has_scepter(me)
	local carapace_danger = th.spiked_carapace
	local reflect_now = bm_scepter or carapace_danger
	local cc_urgent = reflect_now or th.blade_mail or th.blade_mail_ready or th.spiked_carapace_ready
		or th.instant or th.instant_now or th.bkb_active or th.counter or th.counter_active or th.forced_move or th.forced_now
	local any_spec_threat = cc_urgent or th.bkb
	if not any_spec_threat then
		state.auto_coil_escape_until = 0
		return false
	end

	local esc_pos = H.get_escape_target_pos(me)
	local fwd = H.get_forward(me)
	local phased = H.is_phased(me)
	local ok_o = H.can_cast_action(me, "orb", phased)
	local ok_p = H.can_cast_action(me, "phase", false)
	local phase_dur = H.phase_duration(me)
	local phase_rem = phased and H.phase_remaining(me) or 0
	local eff_dur = phased and (((state.auto_coil_phase_dur or 0) > 0.1 and (state.auto_coil_phase_at or 0) > 0 and (now - state.auto_coil_phase_at) <= 4.5) and state.auto_coil_phase_dur or phase_dur) or phase_dur
	local phase_elapsed = phased and math.max(0, eff_dur - phase_rem) or 0
	local half_dur = eff_dur * 0.50
	local ping_pad = math.min(0.10, H.ping() * 0.5)
	local half_reached = phased and ((phase_elapsed >= (half_dur - ping_pad)) or (phase_rem <= (half_dur + ping_pad)))

	if (phased and reflect_now) or (state.orb and state.orb.is_escape) then
		state.auto_coil_escape_until = math.max(state.auto_coil_escape_until or 0, now + 1.5)
	end

	local ok_ww = H.can_cast_action(me, "wind_waker", true)
	local ok_eul = H.can_cast_action(me, "eul", true)
	local cyc_ready = ok_ww or ok_eul

	-- Rule 2 & 3 protection: while Spiked Carapace or BM+Scepter is actively ticking and we have NO Cyclone to replace Phase Shift invulnerability, stay safely phased until reflect ends!
	local hold_phase_for_reflect = phased and reflect_now and (not cyc_ready) and (th.reflect_rem > 0.12) and (phase_rem > (0.22 + H.ping()))

	-- 0. Immediate Phase Shift before Orb when active BM+Scepter, Spiked Carapace, in-range instant CC/silence (Hex/Call/Duel/Silence), or counter/forced/BKB threat hits before Orb castpoint
	if (not phased) and ok_p and (not state.orb) and (reflect_now or th.instant_now or ((th.counter_active or th.bkb_active or th.forced_now) and imminent_eta <= (0.22 + H.ping()))) then
		local sent, sent_ent = H.cast_order(me, "phase", nil, nil, true)
		if sent then
			state.auto_coil_phase_at = now
			state.auto_coil_phase_dur = phase_dur
			H.mark_auto_order_tick()
			H.begin_pending_cast(me, "phase", sent_ent, nil, nil, now, false)
			H.dbg("Auto Coil Escape: Emergency Phase Shift (InstantCC/BM/Carapace)!")
			return true
		end
	end

	-- 1. Launch defensive Escape Orb toward safety avoiding all 6 threat zones (unphased immediately, or after half Phase Shift if Step 0 shielded first)
	if (not state.orb) and ok_o and (not hold_phase_for_reflect) and ((not phased) or (half_reached and not (reflect_now and cyc_ready))) then
		if H.cast_coil_escape_orb(me, mp, esc_pos, fwd, now, phased, closest_enemy, closest_tp, th) then
			H.mark_auto_order_tick()
			H.dbg("Auto Coil Escape: Safe Illusory Orb!")
			return true
		end
	end

	-- 2. Orb is flying -> Phase Shift (measure duration -> cancel at ~50% cast) -> Safe Ethereal Jaunt (or Wind Waker / Eul)
	if state.orb then
		local orb_rem = H.orb_remaining_time(now)
		local orb_dist = state.orb.pos and H.dist2d(mp, state.orb.pos) or 0
		local orb_max_d = state.orb.max_dist or 1950
		local min_unphased_d = (th.counter or th.forced_move or th.bkb) and 680 or 540
		local ok_j = H.can_cast_action(me, "jaunt", true)

		-- 2A. Enter Phase Shift first if ready and not phased yet
		if (not phased) and ok_p and (state.auto_coil_phase_at or 0) < (state.coil_cast_at or 0) and orb_rem > (0.24 + H.ping()) then
			local sent, sent_ent = H.cast_order(me, "phase", nil, nil, true)
			if sent then
				state.auto_coil_phase_at = now
				state.auto_coil_phase_dur = phase_dur
				H.mark_auto_order_tick()
				H.begin_pending_cast(me, "phase", sent_ent, nil, nil, now, false)
				H.dbg(string.format("Auto Coil Escape: Phase Shift (dur=%.2fs, half=%.2fs)!", phase_dur, phase_dur * 0.5))
				return true
			end
		end

		-- 2B. Cancel Phase Shift at half cast (or before Orb expires / if counter-trap or forced pull threatens spot) -> Safe Ethereal Jaunt
		if ok_j and state.orb.pos and (not hold_phase_for_reflect) then
			local orb_expiring = (orb_rem <= (0.34 + H.ping())) or (orb_dist >= (orb_max_d - 180))
			local urgent_trap = phased and (th.counter_active or th.bkb_active or th.forced_now) and (orb_dist >= 520)
			local ready_jaunt = phased and (half_reached or orb_expiring or urgent_trap)
				or ((not phased) and ((orb_dist >= min_unphased_d) or orb_expiring))
			if ready_jaunt then
				local orb_safe, orb_better = H.is_escape_orb_point_safe(me, mp, state.orb.pos, now)
				local my_zone_pen = H.score_coil_threat_zones(mp, th.zones)
				local zone_pen = H.score_coil_threat_zones(state.orb.pos, th.zones)
				local zone_ok = (zone_pen <= 260) or (orb_better and my_zone_pen > 0 and zone_pen < (my_zone_pen * 0.78))
				local defer_to_cyc = reflect_now and cyc_ready and (not orb_safe or zone_pen > 180)
				if (not defer_to_cyc) and ((orb_safe and zone_ok)
					or (orb_better and zone_ok and (H.hp_pct(me) <= 45 or any_spec_threat or half_reached or orb_expiring))) then
					local sent, sent_ent = H.cast_order(me, "jaunt", nil, nil, true)
					if sent then
						state.auto_coil_escape_until = math.min(state.auto_coil_escape_until or 0, now + 0.35)
						H.mark_auto_order_tick()
						H.begin_pending_cast(me, "jaunt", sent_ent, nil, nil, now, false)
						H.dbg(string.format("Auto Coil Escape: Safe Ethereal Jaunt (half=%s, dist=%d)!", tostring(half_reached), math.floor(orb_dist)))
						return true
					end
				end
			end
		end
	end

	-- Hold Phase Shift while awaiting 50% cast OR waiting out active BM+Scepter / Spiked Carapace without Cyclone
	if phased and (hold_phase_for_reflect or ((not half_reached) and phase_rem > (0.20 + H.ping()))) then
		return true
	end

	-- 3. Fallback / Chain continuation: Phase Shift (if unphased) -> cancel at 50% -> self Wind Waker / Eul's Scepter -> Blink fallback
	if (not phased) and ok_p and (not state.orb) and (state.auto_coil_phase_at or 0) < (state.coil_cast_at or 0)
		and any_spec_threat then
		local sent, sent_ent = H.cast_order(me, "phase", nil, nil, true)
		if sent then
			state.auto_coil_phase_at = now
			state.auto_coil_phase_dur = phase_dur
			H.mark_auto_order_tick()
			H.begin_pending_cast(me, "phase", sent_ent, nil, nil, now, false)
			H.dbg(string.format("Auto Coil Escape: Threat Phase Shift (dur=%.2fs)!", phase_dur))
			return true
		end
	end

	-- Against active counter-init / forced-move when no Orb/Jaunt exists, break immediately into Wind Waker (never waste stationary Eul under Chrono/Storm/Black Hole unless reflecting lethal damage!)
	local cyclone_now = ((not phased) or half_reached or (phased and ok_ww and (th.counter_active or th.forced_now)))
	if cyclone_now and cyc_ready then
		local force_eul = reflect_now or th.instant_now or imminent_eta <= 0.45 or H.hp_pct(me) <= 30
		local ok_c, cid = H.cast_self_cyclone(me, mp, now, false, force_eul)
		if ok_c then
			if cid ~= "wind_waker" then
				state.auto_coil_escape_until = 0
			end
			H.mark_auto_order_tick()
			H.dbg("Auto Coil Escape: Self " .. tostring(cid) .. "!")
			return true
		end
	end

	-- 4. Last-resort Blink / Fallen Sky escape if engaged without Blink (Orb/Phase unavailable) against BKB reversal / Counter-init / Forced-move
	if (not state.orb) and ((not phased) or half_reached) and (not H.is_rooted_or_leashed(me)) and (not reflect_now) then
		for _, bid in ipairs({ "blink", "fallen_sky" }) do
			local ok_b, bent, bdef = H.can_cast_action(me, bid, phased)
			if ok_b and bent and bdef then
				local b_range = H.spell_cast_range(me, bent, bdef, bid) - 25
				if b_range < 400 then b_range = 1150 end
				local b_pt = H.find_best_escape_point(me, mp, esc_pos, b_range, now)
				if b_pt and H.score_coil_threat_zones(b_pt, th.zones) <= H.score_coil_threat_zones(mp, th.zones) then
					local sent, sent_ent, used_pos = H.cast_order(me, bid, nil, b_pt, true)
					if sent then
						state.auto_coil_escape_until = 0
						H.mark_auto_order_tick()
						H.begin_pending_cast(me, bid, sent_ent, nil, used_pos, now, false)
						H.dbg("Auto Coil Escape: Threat Blink (" .. bid .. ")!")
						return true
					end
				end
			end
		end
	end

	return false
end

-- Check whether Aghanim's Scepter Dream Coil is currently active on any enemy (returns active, coiled_pos)
function H.is_scepter_coil_live(me, now)
	local has_scepter = (NPC.HasScepter and NPC.HasScepter(me))
		or NPC.HasModifier(me, "modifier_item_ultimate_scepter")
		or NPC.HasModifier(me, "modifier_item_ultimate_scepter_consumed")
		or (NPC.GetItem(me, "item_ultimate_scepter", true) ~= nil)
	if not has_scepter then return false, nil end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false, nil end
	local coil_dur = H.get_coil_duration(me)
	local best_pos, best_d = nil, math.huge
	local cast_rem = ((state.coil_cast_at or 0) > 0) and math.max(0, coil_dur - (now - state.coil_cast_at)) or 0
	for _, htr in pairs(state.enemies) do
		if htr.alive and not htr.dormant and htr.is_coiled and htr.pos then
			local c_rem = ((htr.coil_end or 0) > now) and (htr.coil_end - now) or cast_rem
			local in_scepter_r = (not state.coil_cast_pos) or (H.dist2d(state.coil_cast_pos, htr.pos) <= 785)
			if c_rem >= 1.5 and in_scepter_r then
				local ed = H.dist2d(mp, htr.pos)
				if ed <= 1400 and ed < best_d then
					best_d = ed
					best_pos = htr.pos
				end
			end
		end
	end
	if best_pos then return true, best_pos end
	if cast_rem >= 1.5 and state.coil_cast_pos and H.dist2d(mp, state.coil_cast_pos) <= 1400 then
		for _, htr in pairs(state.enemies) do
			if htr.alive and not htr.dormant and htr.pos and H.dist2d(state.coil_cast_pos, htr.pos) <= 775 then
				return true, htr.pos
			end
		end
	end
	return false, nil
end

-- Passive Auto Usage: Aghanim's Scepter Dream Coil -> Phase Shift -> Self Wind Waker (gliding to flank!) / Eul
function H.run_auto_scepter_windwaker(me, now)
	if not ui.elusive_use_windwaker:Get() then return false end
	if H.is_hero_channelling(me) or H.is_hard_disabled(me, H.is_phased(me)) then
		return false
	end

	local coil_live, coil_enemy_pos = H.is_scepter_coil_live(me, now)
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end

	-- 1. Already cycloned in Wind Waker during Scepter Coil: smoothly glide to a safe flank while Coil keeps shooting!
	if H.is_self_cycloned(me) then
		if coil_live and H.has_wind_waker_cyclone(me) then
			local cyc_rem = H.self_cyclone_remaining(me)
			if cyc_rem > 0.10 and now - state.last_move_at >= 0.10 and H.queue_len() < 2 then
				local esc_pos = H.get_escape_target_pos(me)
				local exit_hp_w = ui.elusive_exit_hp:Get() or 25
				local glide_pos = ((exit_hp_w > 0 and H.hp_pct(me) <= exit_hp_w) or not coil_enemy_pos)
					and esc_pos
					or H.combo_safe_flank_pos(me, mp, coil_enemy_pos, esc_pos, 500, nil)
				NPC.MoveTo(me, glide_pos, false, false, false, false, K.ORDER_ID, false)
				state.last_move_at = now
			end
			return true
		end
		return false
	end

	if not coil_live then return false end
	if H.tick_pending_cast(me, now) then return true end

	-- 2. Inside Phase Shift during active Scepter Dream Coil (from Auto Coil, Auto Dodge, or manual Phase Shift):
	--    at the end of Phase Shift (<= 0.34s), seamlessly lift SELF into Wind Waker / Eul!
	if H.is_phased(me) then
		local phase_rem = H.phase_remaining(me)
		if phase_rem <= (0.18 + H.ping()) then
			local ok_c, cid = H.cast_self_cyclone(me, mp, now, false)
			if ok_c then
				H.mark_auto_order_tick()
				H.dbg("Auto Usage: Scepter Coil Phase Shift -> Self " .. tostring(cid) .. "!")
				return true
			end
		end
		return false
	end

	-- 3. Right after Auto Dream Coil or manual Scepter Dream Coil:
	--    chain Phase Shift (if enabled & ready) -> Wind Waker / Eul so Puck stays invulnerable while Scepter Coil shoots!
	local since_coil = (state.coil_cast_at or 0) > 0 and (now - state.coil_cast_at) or 99
	if since_coil < 0.22 then return false end
	if not H.can_issue_auto_order() then return false end

	local ww_ready = H.can_cast_action(me, "wind_waker", false) or H.can_cast_action(me, "eul", false)
	if not ww_ready then return false end

	-- Step 3A: If "Phase Shift Before Exit" is enabled and Phase Shift is ready (and not yet used for this Coil), pop Phase Shift first!
	local ok_p, phase = H.can_cast_action(me, "phase", false)
	if ui.elusive_phase_stall:Get() and ok_p and phase and (state.auto_scepter_phase_at or 0) < (state.coil_cast_at or 0) then
		local sent, sent_ent = H.cast_order(me, "phase", nil, nil, true)
		if sent then
			state.auto_scepter_phase_at = now
			H.mark_auto_order_tick()
			H.begin_pending_cast(me, "phase", sent_ent, nil, nil, now, false)
			H.dbg("Auto Usage: Scepter Coil -> Phase Shift (then Wind Waker / Eul)!")
			return true
		end
	end

	-- Step 3B: Phase Shift is on CD or disabled -> immediately self-cast Wind Waker (glides to flank!) / Eul!
	local ok_c, cid = H.cast_self_cyclone(me, mp, now, false)
	if ok_c then
		H.mark_auto_order_tick()
		H.dbg("Auto Usage: Scepter Coil -> Self " .. tostring(cid) .. "!")
		return true
	end
	return false
end

-- ============================================================================
-- Auto Phase Shift Dodger (Real Cast-Phase Scanner + Live Linear Sync!)
-- ============================================================================
function H.point_to_segment_dist2d(p, a, b)
	local abx, aby = b.x - a.x, b.y - a.y
	local ab2 = abx * abx + aby * aby
	if ab2 < 0.001 then return H.dist2d(p, a), 0 end
	local t = H.clamp(((p.x - a.x) * abx + (p.y - a.y) * aby) / ab2, 0, 1)
	local dx, dy = p.x - (a.x + abx * t), p.y - (a.y + aby * t)
	return math.sqrt(dx * dx + dy * dy), t
end

-- Compute accurate linear projectile collision radius (uses API radii, wide-wave overrides, then fowRadius fallback)
function H.linear_proj_radius(name, data)
	local best = 0
	if data then
		for _, k in ipairs({ "endRadius", "startRadius", "radius", "end_radius", "start_radius" }) do
			local v = data[k]
			if type(v) == "number" and v > best then
				best = v
			end
		end
	end
	if name and name ~= "" then
		local nl = tostring(name):lower()
		for i = 1, #K.LINEAR_PROJ_RADIUS do
			local ent = K.LINEAR_PROJ_RADIUS[i]
			if nl:find(ent.pat, 1, true) and ent.r > best then
				best = ent.r
			end
		end
	end
	if best > 0 then
		return math.max(95, math.min(420, best))
	end
	local fow = (data and (data.fowRadius or data.fow_radius)) or 160
	return math.max(105, math.min(320, fow * 0.55))
end

-- Distance-adaptive facing check for wide AoE/cone spells (tighter at long range, forgiving at close range)
function H.cast_angle_ok(unit, mp, d, dir, min_cos)
	if not dir then return true end
	local req = min_cos
	if not req then
		if d <= 450 then
			req = 0.38
		elseif d <= 750 then
			req = 0.56
		else
			req = 0.68
		end
	end
	return H.is_facing_pos(unit, mp, req)
end

local function classify_enemy_cast_impl(ab)
	if not ab or not Ability then return false end
	if Entity and type(Entity.IsAbility) == "function" and not Entity.IsAbility(ab) then
		return false
	end
	local eb = Enum and Enum.AbilityBehavior or nil
	if eb then
		if (eb.DOTA_ABILITY_BEHAVIOR_PASSIVE and H.has_behavior(ab, eb.DOTA_ABILITY_BEHAVIOR_PASSIVE))
			or (eb.DOTA_ABILITY_BEHAVIOR_TOGGLE and H.has_behavior(ab, eb.DOTA_ABILITY_BEHAVIOR_TOGGLE))
			or (eb.DOTA_ABILITY_BEHAVIOR_AURA and H.has_behavior(ab, eb.DOTA_ABILITY_BEHAVIOR_AURA))
			or (eb.DOTA_ABILITY_BEHAVIOR_HIDDEN and H.has_behavior(ab, eb.DOTA_ABILITY_BEHAVIOR_HIDDEN)) then
			return false
		end
	end

	if Enum and Enum.TargetTeam and type(Ability.GetTargetTeam) == "function" then
		local tt = Ability.GetTargetTeam(ab)
		if tt ~= nil and tt == Enum.TargetTeam.DOTA_UNIT_TARGET_TEAM_FRIENDLY then
			return false
		end
	end

	local hostile = false
	if type(Ability.GetDamageType) == "function" then
		local dt = Ability.GetDamageType(ab)
		if type(dt) == "number" and dt > 0 then
			hostile = true
		end
	end
	if (not hostile) and type(Ability.GetDamage) == "function" then
		local dmg = Ability.GetDamage(ab)
		if type(dmg) == "number" and dmg > 0 then
			hostile = true
		end
	end
	if (not hostile) and type(Ability.GetLevelSpecialValueFor) == "function" then
		local check_keys = {
			"damage", "impact_damage", "stun_duration", "root_duration",
			"silence_duration", "engorge_damage", "pull_damage", "burst_damage", "fear_duration",
		}
		for i = 1, #check_keys do
			local sv = Ability.GetLevelSpecialValueFor(ab, check_keys[i])
			if type(sv) == "number" and sv > 0 then
				hostile = true
				break
			end
		end
	end
	if not hostile then return false end

	local cast_r = 0
	if type(Ability.GetCastRange) == "function" then
		local cr = Ability.GetCastRange(ab)
		if type(cr) == "number" and cr > 0 then cast_r = cr end
	end
	local aoe_r = 0
	if type(Ability.GetAOERadius) == "function" then
		local ar = Ability.GetAOERadius(ab)
		if type(ar) == "number" and ar > 0 then aoe_r = ar end
	end
	if aoe_r <= 0 and type(Ability.GetLevelSpecialValueFor) == "function" then
		local r_keys = { "radius", "impact_radius", "damage_radius", "strike_radius", "tentacle_range", "distance", "range" }
		for i = 1, #r_keys do
			local sv = Ability.GetLevelSpecialValueFor(ab, r_keys[i])
			if type(sv) == "number" and sv > aoe_r and sv <= 1500 then
				aoe_r = sv
			end
		end
	end

	local is_no_target = eb and eb.DOTA_ABILITY_BEHAVIOR_NO_TARGET and H.has_behavior(ab, eb.DOTA_ABILITY_BEHAVIOR_NO_TARGET)
	local r, dir
	if is_no_target then
		r = H.clamp(math.max(aoe_r, cast_r, 340) + 60, 320, 1250)
		dir = false
	else
		r = H.clamp(math.max(cast_r + math.min(aoe_r, 350), aoe_r + 150, 480) + 80, 420, 1450)
		dir = true
	end

	local delay = nil
	if type(Ability.GetLevelSpecialValueFor) == "function" then
		local d_keys = { "projectile_travel_time", "delay", "impact_delay" }
		for i = 1, #d_keys do
			local sv = Ability.GetLevelSpecialValueFor(ab, d_keys[i])
			if type(sv) == "number" and sv > 0.15 and sv <= 2.5 then
				delay = sv
				break
			end
		end
	end

	return {
		r = r,
		dir = dir,
		delay = delay,
		aoe_r = (aoe_r > 0 and (aoe_r + 45) or 300),
		min_cos = (aoe_r >= 220 and 0.45 or nil),
		dynamic = true,
	}
end

-- Dynamic unknown-spell classifier with memoized cache and blacklist (handles future/new Dota 2 heroes automatically)
function H.classify_enemy_cast(ab, aname)
	if not ab or not aname or aname == "" then return nil end
	local info = K.DANGEROUS_AOE_CASTS[aname]
	if info then return info end
	if K.NON_DODGE_ENEMY_CASTS[aname] then return nil end
	if aname:find("static_remnant", 1, true) then return nil end
	if aname:sub(1, 5) == "item_" then return nil end

	local cached = state.dynamic_cast_cache[aname]
	if cached ~= nil then
		return cached or nil
	end

	local final = classify_enemy_cast_impl(ab) or false
	state.dynamic_cast_cache[aname] = final
	return final or nil
end

-- Detects active Bex Shriek cone / radial channel against Puck
function H.has_active_shriek_threat(me, mp, now)
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos and Entity.IsHero(h) and not NPC.IsIllusion(h) then
			local d = H.dist2d(mp, tr.pos)
			if d <= 1180 then
				local is_chan = NPC.IsChannellingAbility and NPC.IsChannellingAbility(h)
				local has_mod = false
				if (not is_chan) and NPC.GetModifiers then
					local mods = NPC.GetModifiers(h)
					if mods then
						for i = 1, #mods do
							local mn = Modifier.GetName(mods[i])
							if mn and mn:lower():find("bex_shriek", 1, true) then
								has_mod = true
								break
							end
						end
					end
				end
				if is_chan or has_mod then
					local shriek_ab = NPC.GetAbility and NPC.GetAbility(h, "bex_shriek") or nil
					if shriek_ab then
						local scd = Ability.GetCooldown and (Ability.GetCooldown(shriek_ab) or 0) or 0
						local active_chan = has_mod or (is_chan and (Ability.IsChannelling and Ability.IsChannelling(shriek_ab) or scd > 0.1))
						if active_chan then
							if d <= 580 or H.is_facing_pos(h, mp, 0.42) then
								return true, h, d
							end
						end
					end
				end
			end
		end
	end
	return false, nil, math.huge
end

-- Register a directional Burrowstrike dash threat (0.0 cast point, 2000/3000 u/s) into state.linear_projs
function H.register_sk_burrow(me, mp, sk, now, reason)
	if not me or not mp or not sk or not Entity.IsEntity(sk) or not Entity.IsAlive(sk) then return false end
	if Entity.IsSameTeam(me, sk) or NPC.IsIllusion(sk) then return false end
	local sk_pos = Entity.GetAbsOrigin(sk)
	if not sk_pos then return false end
	local has_scepter = (NPC.HasScepter and NPC.HasScepter(sk)) == true
	local ab = NPC.GetAbility and NPC.GetAbility(sk, "sandking_burrowstrike") or nil
	local ab_range = 0
	if ab and Entity.IsAbility(ab) and Ability and type(Ability.GetCastRange) == "function" then
		local rv = Ability.GetCastRange(ab)
		if type(rv) == "number" and rv > 100 then ab_range = rv end
	end
	if ab_range <= 0 then ab_range = has_scepter and 1200 or 775 end
	local speed = has_scepter and 3000 or 2000
	local rad = has_scepter and 190 or 165
	local dist = ab_range + rad + 60
	if H.dist2d(mp, sk_pos) > (dist + 180) then return false end

	-- Real engine projectile takes priority if already tracked
	for _, lp in pairs(state.linear_projs) do
		if (not lp.sk_track) and tostring(lp.name or ""):lower():find("burrowstrike", 1, true) then
			if lp.source and H.same_entity(lp.source, sk) then return false end
		end
	end

	local idx = Entity.GetIndex(sk)
	local key = "sk_burrow_" .. tostring(idx)
	local existing = state.linear_projs[key]
	if existing and (now - (existing.created_t or 0)) <= 0.35 then
		return false
	end

	local fwd = H.get_forward(sk)
	local dx, dy, fl = 1, 0, 0
	if fwd then
		dx, dy, fl = H.norm2d(fwd.x, fwd.y)
	end
	if fl < 0.001 then
		dx, dy = H.norm2d(mp.x - sk_pos.x, mp.y - sk_pos.y)
	end

	-- Leave live_pos nil so time-based travel (origin + dir * elapsed * speed) always advances ETA even while SK is underground
	state.linear_projs[key] = {
		source = sk,
		name = "sandking_burrowstrike",
		origin = H.copy_vec(sk_pos),
		live_pos = nil,
		velocity = Vector(dx * speed, dy * speed, 0),
		dir = Vector(dx, dy, 0),
		dist = dist,
		speed = speed,
		radius = rad,
		created_t = now,
		max_life = (dist / speed) + 0.14,
		sk_track = true,
		sk_unit = sk,
		sk_dir_locked = false,
	}
	H.dbg_throttled("dodge_sk_burrow_" .. tostring(idx), 0.4,
		"Dodger SK Burrowstrike (" .. tostring(reason) .. ") d=" .. tostring(math.floor(H.dist2d(mp, sk_pos))) .. " spd=" .. tostring(speed) .. " r=" .. tostring(rad))
	return true
end

-- Register moving Centaur Hoof Stomp (0.0 cast point, 0.50s windup, 325+ AoE) into delayed_impacts
function H.register_centaur_stomp(me, mp, centaur, now, die_t, reason, mod_name)
	if not me or not mp or not centaur or not Entity.IsEntity(centaur) or not Entity.IsAlive(centaur) then return false end
	if Entity.IsSameTeam(me, centaur) or NPC.IsIllusion(centaur) then return false end
	local c_pos = Entity.GetAbsOrigin(centaur)
	if not c_pos then return false end
	if H.dist2d(mp, c_pos) > 740 then return false end

	local key = "centaur_stomp_" .. tostring(Entity.GetIndex(centaur))
	local exact_hit = (die_t and die_t > now and (die_t - now) <= 1.0) and die_t or nil
	local prev = state.delayed_impacts[key]
	if prev and (now - (prev.created_t or 0)) <= 0.55 then
		if exact_hit and (not prev.has_exact) then
			prev.hit_time = exact_hit
			prev.has_exact = true
			if mod_name then prev.need_mod = mod_name end
		end
		return true
	end

	local hit_t = exact_hit or (now + 0.48)
	state.delayed_impacts[key] = {
		follow_unit = centaur,
		pos = H.copy_vec(c_pos),
		r = 370,
		hit_time = hit_t,
		has_exact = exact_hit ~= nil,
		need_mod = mod_name,
		ab_name = "centaur_hoof_stomp",
		caster = centaur,
		created_t = now,
	}
	H.dbg_throttled("dodge_centaur_stomp_" .. tostring(Entity.GetIndex(centaur)), 0.4,
		"Dodger Centaur Hoof Stomp (" .. tostring(reason) .. ") d=" .. tostring(math.floor(H.dist2d(mp, c_pos))) .. " eta=" .. string.format("%.2fs", hit_t - now))
	return true
end

-- Register 0-cast-point Void Spirit Resonant Pulse (1200 u/s, 500+ radius, Scepter 1.75s silence) into delayed_impacts
function H.register_vs_pulse(me, mp, vs, now, reason)
	if not me or not mp or not vs or not Entity.IsEntity(vs) or not Entity.IsAlive(vs) then return false end
	if Entity.IsSameTeam(me, vs) or NPC.IsIllusion(vs) then return false end
	local vs_pos = Entity.GetAbsOrigin(vs)
	if not vs_pos then return false end
	local d = H.dist2d(mp, vs_pos)
	if d > 560 then return false end
	local key = "vs_pulse_" .. tostring(Entity.GetIndex(vs))
	local prev = state.delayed_impacts[key]
	if prev and (now - (prev.created_t or 0)) <= 0.45 then return false end
	local eta = math.max(0.01, (d - 45) / 1200)
	state.delayed_impacts[key] = {
		pos = H.copy_vec(vs_pos),
		r = 560,
		hit_time = now + eta,
		ab_name = "void_spirit_resonant_pulse",
		caster = vs,
		created_t = now,
	}
	H.dbg_throttled("dodge_vs_pulse_" .. tostring(Entity.GetIndex(vs)), 0.35,
		"Dodger VS Resonant Pulse (" .. tostring(reason) .. ") d=" .. tostring(math.floor(d)) .. " eta=" .. string.format("%.2fs", eta))
	return true
end

-- Real-time Ability.IsInAbilityPhase scanner (heroes slots 0..12, non-hero summons/wards, global Zeus & long-range Sniper, plus delayed-impact promotion!)
function H.scan_enemy_casts(me, mp, now)
	local seen = {}
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos and Entity.IsHero(h) and not NPC.IsIllusion(h) then
			local d_enemy = H.dist2d(mp, tr.pos)
			local uname = NPC.GetUnitName and NPC.GetUnitName(h) or nil
			-- Zero-cast-point Sand King Burrowstrike cooldown-edge detector (only when continuously visible!)
			if uname == "npc_dota_hero_sand_king" and d_enemy <= 1450 then
				local b_ab = NPC.GetAbility and NPC.GetAbility(h, "sandking_burrowstrike") or nil
				if b_ab and (Ability.GetLevel(b_ab) or 0) > 0 then
					local cur_cd = Ability.GetCooldown(b_ab) or 0
					local idx = Entity.GetIndex(h)
					local prev = state.sk_burrow_prev_cd[idx]
					if prev and prev.cd <= 0.10 and cur_cd >= 2.0 and (now - prev.t) <= 0.18 then
						H.register_sk_burrow(me, mp, h, now, "cd_edge")
					end
					state.sk_burrow_prev_cd[idx] = { cd = cur_cd, t = now }
				end
			elseif uname == "npc_dota_hero_void_spirit" and d_enemy <= 580 then
				local rp_ab = NPC.GetAbility and NPC.GetAbility(h, "void_spirit_resonant_pulse") or nil
				if rp_ab and (Ability.GetLevel(rp_ab) or 0) > 0 then
					local cur_cd = Ability.GetCooldown(rp_ab) or 0
					local cur_ch = (Ability.GetCurrentCharges and Ability.GetCurrentCharges(rp_ab)) or -1
					local has_sc = (NPC.HasScepter and NPC.HasScepter(h)) == true
					local idx = Entity.GetIndex(h)
					local prev = state.vs_pulse_prev[idx]
					local used = false
					if prev and (now - prev.t) <= 0.18 then
						if has_sc and cur_ch >= 0 and prev.ch >= 0 and cur_ch < prev.ch then
							used = true
						elseif prev.cd <= 0.10 and cur_cd >= 2.0 then
							used = true
						end
					end
					if used then
						H.register_vs_pulse(me, mp, h, now, "cd_edge")
					end
					state.vs_pulse_prev[idx] = { cd = cur_cd, ch = cur_ch, t = now }
				end
			elseif uname == "npc_dota_hero_centaur" and d_enemy <= 740 then
				local hs_ab = NPC.GetAbility and NPC.GetAbility(h, "centaur_hoof_stomp") or nil
				if hs_ab and (Ability.GetLevel(hs_ab) or 0) > 0 then
					local cur_cd = Ability.GetCooldown(hs_ab) or 0
					local idx = Entity.GetIndex(h)
					local prev = state.centaur_stomp_prev_cd[idx]
					if prev and prev.cd <= 0.10 and cur_cd >= 2.0 and (now - prev.t) <= 0.18 then
						H.register_centaur_stomp(me, mp, h, now, nil, "cd_edge")
					end
					state.centaur_stomp_prev_cd[idx] = { cd = cur_cd, t = now }
				end
			end
			local scan_ok = (d_enemy <= 1650)
				or (uname == "npc_dota_hero_zuus")
			if scan_ok then
				local max_slot = (d_enemy <= 1650) and 12 or 5
				for idx = 0, max_slot do
					local ab = NPC.GetAbilityByIndex(h, idx)
					if ab and Ability.IsInAbilityPhase(ab) then
						local aname = Ability.GetName(ab)
						if aname == "centaur_hoof_stomp" then
							H.register_centaur_stomp(me, mp, h, now, nil, "phase")
						else
							local info = H.classify_enemy_cast(ab, aname)
							if info and d_enemy <= (info.r + 120) then
								local key = tostring(Entity.GetIndex(h)) .. "_" .. aname
								seen[key] = true
								local rec = state.phase_casts[key]
								if not rec then
									local raw_cp = Ability.GetCastPoint(ab) or 0.30
									local cp = math.max(0.04, raw_cp * (raw_cp <= 0.28 and 0.72 or 0.85))
									local delay = (info.delay and info.delay > 0.15) and info.delay or 0
									state.phase_casts[key] = {
										unit = h,
										ab = ab,
										ab_name = aname,
										radius = info.r,
										dir = info.dir,
										min_cos = info.min_cos,
										raw_cp = raw_cp,
										delay = delay,
										aoe_r = info.aoe_r or 310,
										hold_dur = info.hold_dur,
										started_at = now,
										hit_time = now + cp + delay,
									}
									H.dbg_throttled("dodge_cast_" .. aname, 0.4,
										"Dodger scan cast: " .. tostring(aname) .. (info.dynamic and " [dyn]" or "") .. " d=" .. tostring(math.floor(d_enemy)) .. (delay > 0 and (" delay=" .. string.format("%.2f", delay)) or ""))
								end
							end
						end
					end
				end
			end
		end
	end

	-- Lightweight throttled scan for non-hero enemy summons/wards/neutrals (e.g. npc_dota_bex_tendril, Stone Form, Centaur stomp)
	local do_summon_scan = (now - (state.last_summon_cast_scan or 0)) >= 0.04
	if do_summon_scan then
		state.last_summon_cast_scan = now
		if NPCs and type(NPCs.InRadius) == "function" and Enum.TeamType and Enum.TeamType.TEAM_ENEMY then
			local units = NPCs.InRadius(mp, 960, Entity.GetTeamNum(me), Enum.TeamType.TEAM_ENEMY)
			if units then
				for i = 1, #units do
					local u = units[i]
					if u and Entity.IsEntity(u) and Entity.IsAlive(u) and not Entity.IsDormant(u)
						and not Entity.IsHero(u) and not NPC.IsIllusion(u)
						and not (Entity.IsBuilding and Entity.IsBuilding(u))
						and not (NPC.IsStructure and NPC.IsStructure(u))
						and not (NPC.IsLaneCreep and NPC.IsLaneCreep(u)) then
						local up = Entity.GetAbsOrigin(u)
						local d_u = up and H.dist2d(mp, up) or 9999
						for slot = 0, 3 do
							local ab = NPC.GetAbilityByIndex(u, slot)
							if ab and Ability.IsInAbilityPhase(ab) then
								local aname = Ability.GetName(ab)
								local info = H.classify_enemy_cast(ab, aname)
								if info and d_u <= (info.r + 120) then
									local key = "u_" .. tostring(Entity.GetIndex(u)) .. "_" .. aname
									seen[key] = true
									if not state.phase_casts[key] then
										local raw_cp = Ability.GetCastPoint(ab) or 0.30
										local cp = math.max(0.05, raw_cp * 0.85)
										local delay = (info.delay and info.delay > 0.15) and info.delay or 0
										state.phase_casts[key] = {
											unit = u,
											ab = ab,
											ab_name = aname,
											radius = info.r,
											dir = info.dir,
											min_cos = info.min_cos,
											raw_cp = raw_cp,
											delay = delay,
											aoe_r = info.aoe_r or 280,
											hold_dur = info.hold_dur,
											started_at = now,
											hit_time = now + cp + delay,
										}
										H.dbg_throttled("dodge_cast_" .. aname, 0.4,
											"Dodger scan summon cast: " .. tostring(aname) .. (info.dynamic and " [dyn]" or "") .. " d=" .. tostring(math.floor(d_u)))
									end
								end
							end
						end
					end
				end
			end
		end
	else
		-- Preserve non-hero entries between throttled summon scans so they don't flicker
		for k, pc in pairs(state.phase_casts) do
			if type(k) == "string" and k:sub(1, 2) == "u_" and pc.unit and Entity.IsAlive(pc.unit) and now <= (pc.hit_time + 0.12) then
				seen[k] = true
			end
		end
	end

	-- Promote completed delayed-impact casts (e.g. bex_cosmic_horrors, kunkka_torrent, lina_lsa) into state.delayed_impacts
	for k, pc in pairs(state.phase_casts) do
		if not seen[k] then
			if pc.delay and pc.delay > 0.15 then
				local cast_elapsed = now - (pc.started_at or now)
				local ab_cd = (pc.ab and Entity.IsEntity(pc.ab) and Ability.GetCooldown and (Ability.GetCooldown(pc.ab) or 0)) or 0
				local completed = (cast_elapsed >= ((pc.raw_cp or 0.30) * 0.60)) or (ab_cd > 0.1)
				if completed and pc.unit and Entity.IsAlive(pc.unit) then
					local has_exact = false
					for _, lp in pairs(state.loc_projs) do
						if lp.source and H.same_entity(lp.source, pc.unit) and (now - (lp.created_t or 0)) <= 0.35 then
							has_exact = true
							break
						end
					end
					if not has_exact then
						for _, pd in pairs(state.particle_dodges) do
							if pd.name == pc.ab_name and (now - (pd.created_t or 0)) <= 0.35 then
								has_exact = true
								break
							end
						end
					end
					if not has_exact then
						state.delayed_impacts[k] = {
							pos = H.copy_vec(mp),
							r = pc.aoe_r or 310,
							hit_time = now + pc.delay,
							ab_name = pc.ab_name,
							caster = pc.unit,
							created_t = now,
						}
						H.dbg_throttled("dodge_delay_" .. tostring(pc.ab_name), 0.4,
							"Dodger promoted delayed impact: " .. tostring(pc.ab_name) .. " in " .. string.format("%.2fs", pc.delay))
					end
				end
			end
			state.phase_casts[k] = nil
		end
	end
end

function H.is_sidestep_linear(name, rad)
	local low = tostring(name or ""):lower()
	if low:find("burrowstrike", 1, true) or low:find("sk_burrow", 1, true) or low:find("aether_remnant", 1, true) then
		return false
	end
	for i = 1, #K.SIDESTEP_LINEAR_PATTERNS do
		if low:find(K.SIDESTEP_LINEAR_PATTERNS[i], 1, true) then
			return true
		end
	end
	return (type(rad) == "number" and rad > 0 and rad <= 185)
end

local function plan_sidestep_line(me, mp, origin, dir, proj_rad, hull, eta, min_rem)
	if not ui.dodge_sidestep or not ui.dodge_sidestep:Get() then return false, nil, 0 end
	if not origin or not dir then return false, nil, 0 end
	if H.is_phased(me) or H.is_self_cycloned(me) or H.is_hero_channelling(me)
		or H.is_rooted_or_leashed(me) or H.is_hard_disabled(me, false) or state.pending_cast then
		return false, nil, 0
	end
	local lx, ly, ll = H.norm2d(dir.x, dir.y)
	if ll < 0.01 then return false, nil, 0 end

	local dx, dy = mp.x - origin.x, mp.y - origin.y
	local proj_len = math.max(0, dx * lx + dy * ly)
	local cx = origin.x + lx * proj_len
	local cy = origin.y + ly * proj_len
	local vx, vy = mp.x - cx, mp.y - cy
	local perp_d = math.sqrt(vx * vx + vy * vy)
	local real_hull = (NPC.GetHullRadius(me) or 24)
	local need_r = (proj_rad or 130) + real_hull + 20
	if perp_d >= need_r then return false, nil, 0 end

	local ms = math.max(220, NPC.GetMoveSpeed(me) or 320)
	local ux, uy
	if perp_d >= 8 then
		ux, uy = vx / perp_d, vy / perp_d
	else
		local p1x, p1y = -ly, lx
		local p2x, p2y = ly, -lx
		local cp = Input.GetWorldCursorPos()
		if cp and ((cp.x - mp.x) * p2x + (cp.y - mp.y) * p2y) > ((cp.x - mp.x) * p1x + (cp.y - mp.y) * p1y) then
			ux, uy = p2x, p2y
		else
			ux, uy = p1x, p1y
		end
	end

	local rem_guard = (min_rem ~= nil) and min_rem or (0.10 + H.ping())
	local need_walk = math.max(60, need_r - perp_d)
	local walk_t = (need_walk / ms) + 0.12 + H.ping()
	if walk_t > ((eta or 0) - rem_guard) then
		return false, nil, walk_t
	end

	local step_d = need_walk + 35
	local raw_pt = Vector(mp.x + ux * step_d, mp.y + uy * step_d, mp.z)
	local dst = H.find_traversable_near(mp, raw_pt, 160)
	if not dst or H.dist2d(mp, dst) < 45 then
		local alt_walk = need_r + perp_d
		if ((alt_walk / ms) + 0.12 + H.ping()) <= ((eta or 0) - rem_guard) then
			local alt_raw = Vector(mp.x - ux * (alt_walk + 35), mp.y - uy * (alt_walk + 35), mp.z)
			dst = H.find_traversable_near(mp, alt_raw, 160)
		end
	end
	if not dst or H.dist2d(mp, dst) < 45 then return false, nil, walk_t end
	return true, dst, walk_t
end

function H.try_sidestep_line(me, mp, origin, dir, proj_rad, hull, eta, now, label)
	local ok, dst, walk_t = plan_sidestep_line(me, mp, origin, dir, proj_rad, hull, eta, 0.08 + H.ping())
	if not ok or not dst then return false end
	if (now - (state.last_sidestep_at or 0)) >= 0.09 and H.queue_len() < 5 then
		NPC.MoveTo(me, dst, false, false, false, false, K.ORDER_ID, false)
		state.last_sidestep_at = now
		H.dbg_throttled("dodge_sidestep_" .. tostring(label or "line"), 0.55,
			string.format("Auto Sidestep [%s]: eta=%.2fs walk=%.2fs", tostring(label or "line"), eta or 0, walk_t))
	end
	return true
end

function H.avoid_wheel_of_wonder(me, mp, now)
	if not ui.auto_dodge or not ui.auto_dodge:Get() or not ui.dodge_turn_wheel or not ui.dodge_turn_wheel:Get() then
		return false
	end
	if not me or not mp or H.is_phased(me) or H.is_self_cycloned(me) or H.is_hero_channelling(me) or state.pending_cast then
		return false
	end

	local best_wh, best_d = nil, 1e9
	for k, wh in pairs(state.wheel_hazards) do
		if now > (wh.expire_at or 0) then
			state.wheel_hazards[k] = nil
		elseif wh.pos and now >= (wh.active_at or 0) then
			local d = H.dist2d(mp, wh.pos)
			if d <= ((wh.r or 600) + 75) and d < best_d then
				best_wh = wh
				best_d = d
			end
		end
	end

	local has_mesmerize = false
	local mods = NPC.GetModifiers(me)
	if mods then
		for i = 1, #mods do
			local mn = (Modifier.GetName(mods[i]) or ""):lower()
			if mn:find("ringmaster_wheel", 1, true) or mn:find("mesmerize", 1, true) then
				has_mesmerize = true
				break
			end
		end
	end
	if not has_mesmerize and now > (state.wheel_fallback_until or 0) then
		state.wheel_fallback_pt = nil
	end

	if best_wh and best_wh.pos then
		state.wheel_block_attack_until = now + 0.25
		if H.is_facing_pos(me, best_wh.pos, -0.15) then
			if (now - (state.last_wheel_turn_at or 0)) >= 0.14 and H.queue_len() < 5 then
				local ax, ay, al = H.norm2d(mp.x - best_wh.pos.x, mp.y - best_wh.pos.y)
				if al < 0.01 then
					local fwd = H.get_forward(me)
					ax, ay = fwd and -fwd.x or 1, fwd and -fwd.y or 0
				end
				-- Short 55u step opposite Wheel center turns Hero cleanly in-place without running out of the fight
				local raw_turn = Vector(mp.x + ax * 55, mp.y + ay * 55, mp.z)
				local dst = H.clamp_traversable(mp, raw_turn)
				NPC.MoveTo(me, dst, false, false, false, false, K.ORDER_ID, false)
				state.last_wheel_turn_at = now
				H.dbg_throttled("wheel_turn_away", 0.55, "Wheel of Wonder: Turn away (55u) d=" .. tostring(math.floor(best_d)))
			end
			return true
		end
		return false
	end

	if has_mesmerize then
		state.wheel_block_attack_until = now + 0.25
		if (not state.wheel_fallback_pt) or now > (state.wheel_fallback_until or 0) then
			local fwd = H.get_forward(me)
			if fwd then
				-- Lock a single 55u turn point for 0.45s so hero does not re-spin in circles mid-turn
				state.wheel_fallback_pt = H.clamp_traversable(mp, Vector(mp.x - fwd.x * 55, mp.y - fwd.y * 55, mp.z))
				state.wheel_fallback_until = now + 0.45
			end
		end
		if state.wheel_fallback_pt and (now - (state.last_wheel_turn_at or 0)) >= 0.14 and H.queue_len() < 5 then
			NPC.MoveTo(me, state.wheel_fallback_pt, false, false, false, false, K.ORDER_ID, false)
			state.last_wheel_turn_at = now
			H.dbg_throttled("wheel_turn_mod", 0.55, "Wheel of Wonder: Turn away [Mesmerize]")
		end
		return true
	end

	return false
end

function H.steer_wheel_move_pos(mp, dst, now)
	if not ui.auto_dodge or not ui.auto_dodge:Get() or not ui.dodge_turn_wheel or not ui.dodge_turn_wheel:Get() then
		return dst
	end
	if not mp or not dst then return dst end
	local best_wh, best_d = nil, 1e9
	for k, wh in pairs(state.wheel_hazards) do
		if now > (wh.expire_at or 0) then
			state.wheel_hazards[k] = nil
		elseif wh.pos and now >= (wh.active_at or 0) then
			local d = H.dist2d(mp, wh.pos)
			if d <= ((wh.r or 600) + 75) and d < best_d then
				best_wh = wh
				best_d = d
			end
		end
	end
	if not best_wh or not best_wh.pos then return dst end
	local wx, wy, wl = H.norm2d(best_wh.pos.x - mp.x, best_wh.pos.y - mp.y)
	local dx, dy, dl = H.norm2d(dst.x - mp.x, dst.y - mp.y)
	if wl < 0.01 or dl < 0.01 then return dst end
	if (dx * wx + dy * wy) > -0.15 then
		local step_d = H.clamp(H.dist2d(mp, dst), 55, 160)
		return H.clamp_traversable(mp, Vector(mp.x - wx * step_d, mp.y - wy * step_d, mp.z))
	end
	return dst
end

function H.trigger_dodge(me, mp, eta, pad, reason, allow_eul_backup, now, allow_phase, force_eul)
	if allow_phase ~= false and (now - (state.last_dodge_phase_at or 0)) >= 0.35 then
		local ok_p, phase = H.can_cast_action(me, "phase", false)
		if ok_p and phase and H.queue_len() < 6 then
			local sent, sent_ent = H.cast_order(me, "phase", nil, nil, true)
			if sent then
				state.last_dodge_phase_at = now
				state.pending_vec_orb = nil
				H.begin_pending_cast(me, "phase", sent_ent, nil, nil, now, false)
				state.dodge_phase_until = now + math.max(pad or 0.22, math.max(0, eta) + 0.18)
				H.dbg("Auto Dodge [Phase Shift]: " .. tostring(reason))
				return true
			end
		end
	end
	if allow_eul_backup and ui.dodge_use_eul:Get() and not H.is_self_cycloned(me) then
		local ok_c, cid = H.cast_self_cyclone(me, mp, now, false, force_eul == true)
		if ok_c then
			H.dbg("Auto Dodge [" .. tostring(cid) .. "]: " .. tostring(reason))
			return true
		end
	end
	return false
end

function H.run_auto_dodge(me, in_active_action, now, allow_phase)
	local dt = (state.last_dodge_tick > 0) and H.clamp(now - state.last_dodge_tick, 0, 0.2) or 0.033
	state.last_dodge_tick = now

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local hull = (NPC.GetHullRadius(me) or 24) + 28
	local lead = ((ui.dodge_lead_ms:Get() or 110) / 1000.0) + H.ping()

	if ui.dodge_anim:Get() then
		H.scan_enemy_casts(me, mp, now)
	end

	-- Advance simulated targeted projectile positions & clean expired / arrived entries
	for h, pr in pairs(state.targeted_projs) do
		if now > (pr.created_t + 6.0) or (pr.hit_at and (now - pr.hit_at) >= 0.12) then
			state.targeted_projs[h] = nil
		elseif pr.cur_pos and pr.speed > 0 then
			local rem_d = H.dist2d(pr.cur_pos, mp)
			local step = pr.speed * dt
			if step >= rem_d then
				pr.cur_pos = mp
				if not pr.hit_at then
					pr.hit_at = now
					pr.impact_t = now
				end
			else
				pr.cur_pos = H.extend2d(pr.cur_pos, mp, step)
				pr.impact_t = now + ((rem_d - step) / pr.speed)
				if pr.server_max_t and pr.server_max_t > now then
					pr.impact_t = math.min(pr.impact_t, pr.server_max_t)
				end
			end
		end
	end

	-- Sync live LinearProjectiles only when linear dodge is enabled or linear projectiles are tracked
	local live_lp = {}
	if (ui.dodge_linear:Get() or next(state.linear_projs) ~= nil)
		and LinearProjectiles and type(LinearProjectiles.GetAll) == "function" then
		local all_lp = LinearProjectiles.GetAll()
		if all_lp then
			for i = 1, #all_lp do
				local lp = all_lp[i]
				if lp.handle then
					live_lp[lp.handle] = lp
					local vlen = lp.velocity and lp.velocity:Length2D() or 0
					local is_our_orb = (state.orb and state.orb.handle == lp.handle)
						or ((not lp.source) and lp.start_position and vlen >= 450 and vlen <= 1250 and (
							(state.orb and state.orb.origin and H.dist2d(lp.start_position, state.orb.origin) <= 280)
							or (((now - (state.last_orb_cast_at or 0)) <= 0.45 or (state.pending_cast and state.pending_cast.id == "orb"))
								and H.dist2d(lp.start_position, mp) <= 280)
						))
					local is_ally = lp.source and Entity.IsSameTeam(me, lp.source)
					if not is_our_orb and not is_ally and not state.linear_projs[lp.handle] and lp.position and lp.velocity then
						local min_start_ok = (lp.source ~= nil) or (lp.start_position and H.dist2d(lp.start_position, mp) > 80)
						if vlen >= 120 and lp.start_position and min_start_ok then
							local dist = (lp.max_dist and lp.max_dist > 0) and lp.max_dist or 1600
							local lp_name = lp.fullName or lp.name or ("linear_" .. tostring(lp.handle))
							local lp_low = tostring(lp_name):lower()
							local is_mirana_arrow = lp_low:find("mirana_arrow", 1, true) ~= nil
								or lp_low:find("mirana_spell_arrow", 1, true) ~= nil
								or lp_low:find("spell_arrow", 1, true) ~= nil
								or (lp.source and Entity.IsEntity(lp.source) and NPC.GetUnitName and NPC.GetUnitName(lp.source) == "npc_dota_hero_mirana") == true
							if is_mirana_arrow then
								-- Let Umbrella built-in dodger handle Mirana Sacred Arrow
							elseif lp_low:find("static_remnant", 1, true) or lp_low:find("stormspirit_remnant", 1, true) then
								-- Handled strictly at <= 260 + hull in 2G (do not early-dodge sliding Remnant outside trigger radius)
							elseif lp_low:find("assassinate", 1, true) or lp_low:find("crosshair", 1, true) then
								-- Ignore Sniper Assassinate aim/tracer visuals; bullet is tracked via OnProjectile
							elseif lp_low:find("ringmaster_wheel_projectile", 1, true) and not lp_low:find("dagger", 1, true) then
								if ui.dodge_turn_wheel and ui.dodge_turn_wheel:Get() then
									local wkey = "lin_" .. tostring(lp.handle)
									local end_p = Vector(
										lp.start_position.x + (lp.velocity.x / vlen) * dist,
										lp.start_position.y + (lp.velocity.y / vlen) * dist,
										lp.start_position.z or 0
									)
									local flight_t = dist / vlen
									state.wheel_hazards[wkey] = state.wheel_hazards[wkey] or {
										pos = H.copy_vec(end_p),
										r = 600,
										active_at = now + flight_t - 0.12,
										expire_at = now + flight_t + 4.3,
										locked = true,
									}
								end
							else
								state.linear_projs[lp.handle] = {
									source = lp.source,
									name = lp_name,
									origin = lp.start_position,
									live_pos = lp.position,
									velocity = lp.velocity,
									dir = Vector(lp.velocity.x / vlen, lp.velocity.y / vlen, 0),
									dist = dist,
									speed = vlen,
									radius = H.linear_proj_radius(lp_name, lp),
									created_t = now,
									max_life = dist / vlen,
								}
							end
						end
					end
				end
			end
		end
	end
	for h, lp in pairs(state.linear_projs) do
		if lp.sk_track then
			if now > (lp.created_t + lp.max_life + 0.15) or (not lp.sk_unit) or (not Entity.IsAlive(lp.sk_unit)) then
				state.linear_projs[h] = nil
			elseif not Entity.IsDormant(lp.sk_unit) then
				local sp = Entity.GetAbsOrigin(lp.sk_unit)
				if sp and lp.origin then
					local mdx, mdy = sp.x - lp.origin.x, sp.y - lp.origin.y
					local moved = math.sqrt(mdx * mdx + mdy * mdy)
					if moved >= 25 then
						lp.dir = Vector(mdx / moved, mdy / moved, 0)
						lp.sk_dir_locked = true
					end
				end
			end
		else
			local live = live_lp[h]
			if live and live.position and live.velocity then
				lp.seen_live = true
				lp.live_pos = live.position
				local vlen = live.velocity:Length2D()
				if vlen > 10 then
					lp.speed = vlen
					lp.dir = Vector(live.velocity.x / vlen, live.velocity.y / vlen, 0)
				end
			elseif (lp.seen_live and (now - lp.created_t) >= 0.08) or (now > (lp.created_t + lp.max_life + 0.3)) then
				state.linear_projs[h] = nil
			end
		end
	end
	for idx, at in pairs(state.anim_threats) do
		if now > (at.hit_time + 0.15) or not at.unit or not Entity.IsAlive(at.unit) then
			state.anim_threats[idx] = nil
		end
	end
	for k, lp in pairs(state.loc_projs) do
		if now > ((lp.impact_t or 0) + 0.18) then
			state.loc_projs[k] = nil
		end
	end
	for k, di in pairs(state.delayed_impacts) do
		local dead_follow = di.follow_unit and ((not Entity.IsEntity(di.follow_unit)) or (not Entity.IsAlive(di.follow_unit)))
		local lost_windup = di.need_mod and di.follow_unit and now < ((di.hit_time or 0) - 0.12)
			and (now - (di.created_t or 0)) >= 0.06 and not NPC.HasModifier(di.follow_unit, di.need_mod)
		if now > ((di.hit_time or 0) + 0.16) or dead_follow or lost_windup then
			state.delayed_impacts[k] = nil
		elseif di.follow_unit and Entity.IsEntity(di.follow_unit) and Entity.IsAlive(di.follow_unit) then
			local fp = Entity.GetAbsOrigin(di.follow_unit)
			if fp then di.pos = fp end
		end
	end
	for k, pd in pairs(state.particle_dodges) do
		if now > ((pd.hit_time or 0) + 0.16) then
			state.particle_dodges[k] = nil
		end
	end
	for k, md in pairs(state.mod_dodges) do
		if now > ((md.hit_time or 0) + 0.15) or not NPC.HasModifier(me, md.mod_name) then
			state.mod_dodges[k] = nil
		end
	end

	-- Quick-release Phase Shift after dodged threat passes (verifies ALL threat pools & preserves Scepter Coil!)
	if H.is_phased(me) then
		if ui.dodge_quick_release:Get() and state.dodge_phase_until > 0 and now >= state.dodge_phase_until then
			if (not in_active_action) and ui.elusive_use_windwaker:Get() and H.is_scepter_coil_live(me, now) then
				return false
			end
			local still_danger = false
			for _, pr in pairs(state.targeted_projs) do
				local eta = pr.impact_t - now
				if (eta <= 0.25 and eta >= -0.05) or (pr.dodgeable == false and eta >= -0.08 and eta <= 0.45) then
					still_danger = true
					break
				end
			end
			if not still_danger then
				for _, pc in pairs(state.phase_casts) do
					local eta = pc.hit_time - now
					if eta <= 0.25 and eta >= -0.05 then still_danger = true; break end
				end
			end
			if not still_danger then
				for _, lp in pairs(state.linear_projs) do
					local cur_pos = lp.live_pos or (lp.origin + lp.dir:Scaled(math.max(0, now - lp.created_t) * lp.speed))
					local rem_dist = lp.dist - H.dist2d(lp.origin, cur_pos)
					if rem_dist > 0 then
						local end_pos = cur_pos + lp.dir:Scaled(rem_dist)
						local perp_d, seg_t = H.point_to_segment_dist2d(mp, cur_pos, end_pos)
						if perp_d <= (lp.radius + hull) then
							local eta = (seg_t * rem_dist) / math.max(1, lp.speed)
							if eta <= 0.28 and eta >= -0.04 then still_danger = true; break end
						end
					end
				end
			end
			if not still_danger then
				for _, at in pairs(state.anim_threats) do
					local eta = at.hit_time - now
					if eta <= 0.25 and eta >= -0.05 then still_danger = true; break end
				end
			end
			if not still_danger then
				for _, lp in pairs(state.loc_projs) do
					if lp.target_pos and H.dist2d(mp, lp.target_pos) <= ((lp.radius or 290) + hull) then
						local eta = (lp.impact_t or now) - now
						if eta <= 0.28 and eta >= -0.05 then still_danger = true; break end
					end
				end
			end
			if not still_danger then
				for _, di in pairs(state.delayed_impacts) do
					if di.pos and H.dist2d(mp, di.pos) <= ((di.r or 310) + hull) then
						local eta = (di.hit_time or now) - now
						if eta <= 0.28 and eta >= -0.05 then still_danger = true; break end
					end
				end
			end
			if not still_danger then
				for _, pd in pairs(state.particle_dodges) do
					if pd.pos and H.dist2d(mp, pd.pos) <= ((pd.r or 280) + hull) then
						local eta = (pd.hit_time or now) - now
						if eta <= 0.28 and eta >= -0.05 then still_danger = true; break end
					end
				end
			end
			if not still_danger then
				for _, md in pairs(state.mod_dodges) do
					local eta = (md.hit_time or now) - now
					if eta <= 0.28 and eta >= -0.05 then still_danger = true; break end
				end
			end
			if not still_danger and state.storm_ball_units then
				for sh, sb_q in pairs(state.storm_ball_units) do
					if type(sb_q) == "table" and sb_q.in_ball and Entity.IsEntity(sh) and Entity.IsAlive(sh) then
						local shp = Entity.GetAbsOrigin(sh)
						if shp and H.dist2d(mp, shp) <= 980 then
							local orc_q = NPC.GetItem(sh, "item_bloodthorn", true) or NPC.GetItem(sh, "item_orchid", true)
							if orc_q and (Ability.GetCooldown(orc_q) or 0) <= 0.15 and (NPC.GetMana(sh) or 0) >= (Ability.GetManaCost(orc_q) or 0) then
								still_danger = true
								break
							end
						end
					end
				end
			end
			if not still_danger and H.has_active_shriek_threat(me, mp, now) then
				still_danger = true
			end
			if not still_danger then
				local my_mods = NPC.GetModifiers(me)
				if my_mods then
					for i = 1, #my_mods do
						local m = my_mods[i]
						local mn = Modifier.GetName(m)
						if mn and K.DELAYED_DODGE_MODS[mn] then
							local rem = (Modifier.GetDieTime(m) or 0) - now
							if rem > 0 and rem <= 0.30 then still_danger = true; break end
						end
					end
				end
			end
			if not still_danger then
				state.dodge_phase_until = 0
				if in_active_action then
					state.dodge_release_until = now + 0.20
				elseif not NPC.IsAttacking(me) then
					if H.needs_stop_to_break_phase() then H.break_phase_for_cast(me) end
					local cp = Input.GetWorldCursorPos()
					if cp then NPC.MoveTo(me, cp, false, false, false, true, K.ORDER_ID, false) end
				end
			end
		end
		return false
	end

	if state.pending_cast and state.pending_cast.id == "phase" and now < state.pending_cast.until_at then
		return false
	end

	if not ui.auto_dodge:Get() or H.is_self_cycloned(me) then return false end
	local can_phase = (allow_phase ~= false) and H.can_cast_action(me, "phase", false)
	local can_eul_bak = ui.dodge_use_eul:Get() and (H.can_cast_action(me, "wind_waker", false) or H.can_cast_action(me, "eul", false))
	if not can_phase and not can_eul_bak then
		if state.linear_projs then
			for _, lp in pairs(state.linear_projs) do
				if lp.sk_track then
					H.dbg_throttled("sk_cant_cast", 0.35, "SK Burrow skip: phase/eul unavailable (stunned=" .. tostring(NPC.IsStunned(me)) .. ", silenced=" .. tostring(NPC.IsSilenced(me)) .. ")")
					break
				end
			end
		end
		return false
	end

	local my_hp = H.hp_pct(me)
	local my_mp = H.mp_pct(me)
	local puckish_thr = ui.dodge_puckish_hp:Get() or 65

	-- 0. Delayed-Impact Lethal/Pull Modifiers on Puck (Laguna Blade, Finger of Death, Reaper's Scythe, Enemy X-Marks!)
	if ui.dodge_spells:Get() then
		local my_mods = NPC.GetModifiers(me)
		if my_mods then
			for i = 1, #my_mods do
				local m = my_mods[i]
				local mn = Modifier.GetName(m)
				if mn and K.DELAYED_DODGE_MODS[mn] then
					local rem = (Modifier.GetDieTime(m) or 0) - now
					local is_enemy_mod = true
					if mn == "modifier_kunkka_x_marks_the_spot" then
						local caster = Modifier.GetCaster and Modifier.GetCaster(m) or nil
						if caster and Entity.IsSameTeam(me, caster) then is_enemy_mod = false end
					end
					if is_enemy_mod and rem > 0 and rem <= (lead + 0.04) then
						if H.trigger_dodge(me, mp, rem, 0.26, "Delayed mod: " .. mn, true, now, allow_phase) then
							return true
						end
					end
				end
			end
		end
	end

	-- 0B. Pre-Phase Shift Facing Turn (Feature 5): lookahead window right before imminent dodge so 0-turn Blink exits cleanly!
	if can_phase and ui.pre_phase_facing and ui.pre_phase_facing:Get() and (in_active_action or not H.is_manual_paused(now)) then
		local imminent_pre = false
		local pre_hi = lead + 0.20
		for _, pr in pairs(state.targeted_projs) do
			local eta = pr.impact_t - now
			if (not pr.is_attack) and eta > lead and eta <= pre_hi then imminent_pre = true; break end
		end
		if not imminent_pre then
			for _, pc in pairs(state.phase_casts) do
				local eta = pc.hit_time - now
				if eta > lead and eta <= pre_hi then imminent_pre = true; break end
			end
		end
		if imminent_pre then
			local lt = state.locked_target or state.preview_target
			local ltr = lt and state.enemies[lt] or nil
			local ltp = (lt and ltr) and H.target_pos(lt, ltr) or nil
			H.try_pre_phase_facing(me, mp, lt, ltp, H.get_escape_target_pos(me), now)
		end
	end

	-- 1. Targeted Projectiles (Spells, Lethal Attacks, optional out-of-combo Puckish farming)
	for h, pr in pairs(state.targeted_projs) do
		local eta = pr.impact_t - now
		if eta <= lead and eta >= -0.06 then
			local should_dodge = false
			local eul_ok = false
			if not pr.is_attack and ui.dodge_spells:Get() then
				should_dodge = true
				eul_ok = true
			elseif pr.is_attack then
				local src = pr.source
				local src_dmg = (src and Entity.IsNPC(src)) and (NPC.GetTrueMaximumDamage(src) or 80) or 100
				local lethal = ui.dodge_lethal:Get() and (Entity.GetHealth(me) <= (src_dmg * 1.35))
				local enemy_nuke_ready = false
				if (not in_active_action) and ui.dodge_puckish:Get() then
					for eh, etr in pairs(state.enemies) do
						if etr.alive and not etr.dormant and etr.pos and etr.has_ready_nuke
							and not etr.stunned and not etr.silenced and H.dist2d(mp, etr.pos) <= 950 then
							enemy_nuke_ready = true
							break
						end
					end
				end
				-- Puckish innate does not heal from tower attacks; only farm enemy hero attacks
				local puckish_farm = (not in_active_action) and (not NPC.IsAttacking(me)) and (not enemy_nuke_ready) and ui.dodge_puckish:Get()
					and (my_hp <= puckish_thr or my_mp <= puckish_thr)
					and (src and Entity.IsNPC(src) and NPC.IsHero(src))
				if lethal then
					should_dodge = true
					eul_ok = true
				elseif puckish_farm then
					should_dodge = true
				end
			end
			if should_dodge then
				local is_force_eul = (pr.is_attack == true) and eul_ok
				local pad = 0.22
				if pr.is_assassinate then
					if pr.fog_unknown and pr.max_impact_t then
						pad = math.max(0.36, (pr.max_impact_t - now) + 0.18)
					else
						pad = 0.34
					end
				end
				if H.trigger_dodge(me, mp, eta, pad, "Targeted projectile (" .. tostring(pr.name) .. ")", eul_ok, now, allow_phase, is_force_eul) then
					state.targeted_projs[h] = nil
					return true
				end
			end
		end
	end

	-- 2. Linear Skillshots (prefer sidestepping laterally on Powershot / Impalement / arrows, falling back to Phase Shift only when genuinely inside hitbox and unable to walk out!)
	-- Also runs synthetic Sand King Burrowstrike dash entries even if dodge_linear is disabled
	local lin_dodge_on = ui.dodge_linear:Get()
	local deferred_sidestep = nil
	if lin_dodge_on or next(state.linear_projs) ~= nil then
		local real_hull = NPC.GetHullRadius(me) or 24
		local lead_ms_only = math.max(0.06, ((ui.dodge_lead_ms:Get() or 110) / 1000.0) * 0.80)
		for h, lp in pairs(state.linear_projs) do
			if not (lin_dodge_on or lp.sk_track) then
				goto continue_lin_dodge
			end
			local elapsed = math.max(0, now - lp.created_t)
			local cur_pos = lp.live_pos or (lp.origin + lp.dir:Scaled(elapsed * lp.speed))
			local traveled = H.dist2d(lp.origin, cur_pos)
			local rem_dist = lp.dist - traveled
			if rem_dist > 0 then
				local end_pos = cur_pos + lp.dir:Scaled(rem_dist)
				local perp_d, seg_t = H.point_to_segment_dist2d(mp, cur_pos, end_pos)
				local sk_pad = (lp.sk_track and not lp.sk_dir_locked) and 25 or 0
				if perp_d <= (lp.radius + hull + sk_pad) then
					local is_burrow = lp.sk_track or tostring(lp.name or ""):lower():find("burrowstrike", 1, true) ~= nil
					local center_dist = seg_t * rem_dist
					local front_dist = is_burrow and math.max(0, center_dist - (lp.radius + real_hull)) or center_dist
					local eta = front_dist / math.max(1, lp.speed)
					local angle_ok = true
					if lp.sk_track and (not lp.sk_dir_locked) and lp.sk_unit and Entity.IsAlive(lp.sk_unit) then
						local d_sk = H.dist2d(mp, lp.origin)
						if d_sk > 220 then
							angle_ok = H.cast_angle_ok(lp.sk_unit, mp, d_sk, true, 0.50)
						end
					end
					if angle_ok then
						local prefer_side = ui.dodge_sidestep and ui.dodge_sidestep:Get() and H.is_sidestep_linear(lp.name, lp.radius)
						local phase_lead = is_burrow and math.max(lead, 0.45) or (prefer_side and (lead_ms_only + H.ping()) or lead)
						if prefer_side and eta > (phase_lead + 0.04) then
							if (not deferred_sidestep) and (not in_active_action or eta <= 0.65) and eta <= math.max(lead, 0.90) then
								local ok_ss, ss_dst, ss_walk_t = plan_sidestep_line(me, mp, cur_pos, lp.dir, lp.radius, hull, eta, phase_lead)
								if ok_ss and ss_dst then
									deferred_sidestep = { dst = ss_dst, eta = eta, walk_t = ss_walk_t, label = lp.name }
								end
							end
						end
						-- Outside true collision radius (only outer +28 padding touched) -> no Phase Shift needed!
						if prefer_side and perp_d > (lp.radius + real_hull + 10) then
							eta = -999
						end
						if eta <= phase_lead and eta >= -0.04 then
							local hold_pad = is_burrow and math.min(0.55, math.max(0.32, (center_dist / math.max(1, lp.speed)) + 0.18)) or 0.25
							if H.trigger_dodge(me, mp, eta, hold_pad, "Linear skillshot (" .. tostring(lp.name) .. ")", true, now, allow_phase) then
								state.linear_projs[h] = nil
								return true
							end
						elseif lp.sk_track then
							H.dbg_throttled("sk_wait_eta", 0.25, "SK Burrow wait: eta=" .. string.format("%.2f", eta) .. " lead=" .. string.format("%.2f", phase_lead) .. " perp=" .. tostring(math.floor(perp_d)))
						end
					elseif lp.sk_track then
						H.dbg_throttled("sk_skip_ang", 0.35, "SK Burrow skip: angle_ok=false perp=" .. tostring(math.floor(perp_d)) .. " eta=" .. string.format("%.2f", eta))
					end
				elseif lp.sk_track then
					H.dbg_throttled("sk_skip_perp", 0.35, "SK Burrow skip: perp=" .. tostring(math.floor(perp_d)) .. " > " .. tostring(math.floor(lp.radius + hull + sk_pad)) .. " locked=" .. tostring(lp.sk_dir_locked))
				end
			elseif lp.sk_track then
				H.dbg_throttled("sk_skip_rem", 0.35, "SK Burrow skip: rem_dist=" .. tostring(math.floor(rem_dist)))
			end
			::continue_lin_dodge::
		end

		-- 2-Pre: Proactive lateral sidestep during Windrunner Powershot 1.0s channel before the arrow even launches!
		if lin_dodge_on and ui.dodge_sidestep and ui.dodge_sidestep:Get() then
			for u, etr in pairs(state.enemies) do
				if etr.alive and not etr.dormant and etr.pos then
					local is_ps = (etr.channel_spell and etr.channel_name == "windrunner_powershot")
					if (not is_ps) and NPC.IsChannellingAbility(u) then
						local ch_ab = NPC.GetChannellingAbility and NPC.GetChannellingAbility(u) or nil
						if ch_ab and Ability.GetName(ch_ab) == "windrunner_powershot" then is_ps = true end
					end
					if is_ps then
						local d = H.dist2d(mp, etr.pos)
						if d > 80 and d <= 2400 then
							local fwd = H.get_forward(u)
							if fwd then
								local ab = NPC.GetAbility(u, "windrunner_powershot")
								local ch_rem = (ab and Ability.GetChannelTimeRemaining and Ability.GetChannelTimeRemaining(ab)) or 0.45
								local end_p = Vector(etr.pos.x + fwd.x * 2800, etr.pos.y + fwd.y * 2800, etr.pos.z)
								local perp_d = H.point_to_segment_dist2d(mp, etr.pos, end_p)
								if perp_d <= (145 + hull) then
									local est_eta = math.max(0.18, ch_rem + (d / 3000))
									if not deferred_sidestep and (not in_active_action) then
										local ok_ss, ss_dst, ss_walk_t = plan_sidestep_line(me, mp, etr.pos, fwd, 130, hull, est_eta, 0.08 + H.ping())
										if ok_ss and ss_dst then
											deferred_sidestep = { dst = ss_dst, eta = est_eta, walk_t = ss_walk_t, label = "windrunner_powershot" }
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

	-- 2B. Lobbed Ground-Targeted Projectiles (OnProjectileLoc — e.g. Bex Cosmic Horrors!)
	if ui.dodge_spells:Get() or ui.dodge_linear:Get() then
		for k, lp in pairs(state.loc_projs) do
			if lp.target_pos and H.dist2d(mp, lp.target_pos) <= ((lp.radius or 290) + hull) then
				local eta = (lp.impact_t or now) - now
				if eta <= lead and eta >= -0.05 then
					if H.trigger_dodge(me, mp, eta, 0.28, "Lobbed AoE proj (" .. tostring(lp.name) .. ")", true, now, allow_phase) then
						state.loc_projs[k] = nil
						return true
					end
				end
			end
		end
	end

	-- 2C. Instant-Latch / Delayed Debuff Modifiers (OnModifierCreate — e.g. Bex Eldritch Grasp / Howling Mass tentacle!)
	if ui.dodge_spells:Get() then
		for k, md in pairs(state.mod_dodges) do
			local eta = (md.hit_time or now) - now
			if eta <= lead and eta >= -0.05 then
				if H.trigger_dodge(me, mp, eta, md.pad or 0.26, "Latch mod (" .. tostring(md.mod_name) .. ")", true, now, allow_phase) then
					state.mod_dodges[k] = nil
					return true
				end
			end
		end
	end

	-- 2D. Delayed Ground Impacts (promoted casts + zero-cast-point enemy AoE buffs like Bex Eldritch Grasp)
	if ui.dodge_anim:Get() or ui.dodge_spells:Get() then
		for k, di in pairs(state.delayed_impacts) do
			if di.pos and H.dist2d(mp, di.pos) <= ((di.r or 310) + hull) then
				local eta = (di.hit_time or now) - now
				if eta <= lead and eta >= -0.05 then
					if H.trigger_dodge(me, mp, eta, 0.28, "Delayed impact (" .. tostring(di.ab_name) .. ")", true, now, allow_phase) then
						state.delayed_impacts[k] = nil
						return true
					end
				end
			end
		end
	end

	-- 2E. Particle Warning Ground AoEs (OnParticleCreate / OnParticleUpdate)
	if ui.dodge_anim:Get() or ui.dodge_spells:Get() then
		for k, pd in pairs(state.particle_dodges) do
			if pd.pos and H.dist2d(mp, pd.pos) <= ((pd.r or 280) + hull) then
				local eta = (pd.hit_time or now) - now
				if eta <= lead and eta >= -0.05 then
					if H.trigger_dodge(me, mp, eta, 0.28, "Particle AoE (" .. tostring(pd.name) .. ")", true, now, allow_phase) then
						state.particle_dodges[k] = nil
						return true
					end
				end
			end
		end
	end

	-- 2F. Active Channeled Cone / Radial Waves (e.g. Bex Shriek 4s channel)
	if ui.dodge_anim:Get() or ui.dodge_linear:Get() then
		local shriek_hit, shriek_u, shriek_d = H.has_active_shriek_threat(me, mp, now)
		if shriek_hit then
			if H.trigger_dodge(me, mp, 0.05, 0.55, "Active Bex Shriek d=" .. tostring(math.floor(shriek_d)), true, now, allow_phase) then
				return true
			end
		end
	end

	-- 3. Dangerous Casts via Real-Time Ability.IsInAbilityPhase Scanner (distance-adaptive facing check!)
	if ui.dodge_anim:Get() then
		for key, pc in pairs(state.phase_casts) do
			if pc.unit and Entity.IsAlive(pc.unit) and not Entity.IsDormant(pc.unit) then
				local up = Entity.GetAbsOrigin(pc.unit)
				if up then
					local d = H.dist2d(mp, up)
					local eta = pc.hit_time - now
					local angle_ok = H.cast_angle_ok(pc.unit, mp, d, pc.dir, pc.min_cos)
					if angle_ok and d <= pc.radius and eta <= lead and eta >= -0.05 then
						if H.trigger_dodge(me, mp, eta, pc.hold_dur or 0.28, "Cast phase (" .. tostring(pc.ab_name) .. ")", true, now, allow_phase) then
							state.phase_casts[key] = nil
							return true
						end
					end
				end
			end
		end

		-- Backup: OnUnitAnimation triggers
		for idx, at in pairs(state.anim_threats) do
			if at.unit and Entity.IsAlive(at.unit) and not Entity.IsDormant(at.unit) then
				local up = Entity.GetAbsOrigin(at.unit)
				if up then
					local d = H.dist2d(mp, up)
					local eta = at.hit_time - now
					local angle_ok = H.cast_angle_ok(at.unit, mp, d, at.dir, at.min_cos)
					if angle_ok and d <= at.radius and eta <= lead and eta >= -0.04 then
						if H.trigger_dodge(me, mp, eta, at.hold_dur or 0.26, "Enemy AoE anim (" .. tostring(at.ab_name) .. ")", true, now, allow_phase) then
							state.anim_threats[idx] = nil
							return true
						end
					end
				end
			end
		end
	end

	if deferred_sidestep and deferred_sidestep.dst then
		if (now - (state.last_sidestep_at or 0)) >= 0.09 and H.queue_len() < 5 then
			NPC.MoveTo(me, deferred_sidestep.dst, false, false, false, false, K.ORDER_ID, false)
			state.last_sidestep_at = now
			H.dbg_throttled("dodge_sidestep_" .. tostring(deferred_sidestep.label or "line"), 0.55,
				string.format("Auto Sidestep [%s]: eta=%.2fs walk=%.2fs", tostring(deferred_sidestep.label or "line"), deferred_sidestep.eta or 0, deferred_sidestep.walk_t or 0))
		end
		return true
	end

	return false
end

-- ============================================================================
-- Auto Interrupt & Auto Killsteal & Passive Orb Helper
-- ============================================================================
function H.run_auto_interrupt(me, now)
	if not ui.auto_interrupt:Get() then return false end
	local allow_break_phase = (not ui.keep_phase:Get()) and (state.dodge_phase_until or 0) <= now
	if H.is_phased(me) and not allow_break_phase then return false end
	if H.is_hero_channelling(me) or H.tick_pending_cast(me, now) or not H.can_issue_auto_order() then return false end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local target, tr_t, target_is_tp = nil, nil, false
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and not tr.invuln and not tr.out_of_game and tr.pos and H.dist2d(mp, tr.pos) <= 1150 then
			local is_tp = ui.interrupt_tp:Get() and (tr.channel_tp or NPC.HasModifier(h, "modifier_teleporting"))
			local is_chan = ui.interrupt_channels:Get() and (tr.channel_spell or (NPC.IsChannellingAbility(h) and not NPC.HasModifier(h, "modifier_teleporting")))
			if is_tp or is_chan then
				target, tr_t, target_is_tp = h, tr, (is_tp and not is_chan)
				break
			end
		end
	end
	if not target or not tr_t then return false end

	local dist = H.dist2d(mp, tr_t.pos)
	for _, mname in ipairs(ui.interrupt_tools:ListEnabled() or {}) do
		if mname == K.ITEMS.hex.menu and not tr_t.immune and not tr_t.linken and not tr_t.lotus then
			local ok, it = H.can_cast_action(me, "hex", allow_break_phase)
			if ok and it and dist <= H.spell_cast_range(me, it, K.ITEMS.hex, "hex") then
				local sent, sent_ent = H.cast_order(me, "hex", target, tr_t.pos, true)
				if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "hex", sent_ent, target, tr_t.pos, now); return true end
			end
		elseif mname == K.ITEMS.eul.menu and not tr_t.immune and not tr_t.linken and not tr_t.lotus then
			-- Preserve Wind Waker / Eul for self-cast while Aghanim's Scepter Dream Coil is live!
			local reserve_ww = ui.elusive_use_windwaker:Get() and H.is_scepter_coil_live(me, now)
			local id = (not reserve_ww) and (H.can_cast_action(me, "wind_waker", allow_break_phase) and "wind_waker" or (H.can_cast_action(me, "eul", allow_break_phase) and "eul" or nil)) or nil
			if id then
				local it, def = H.get_action_entity(me, id)
				if it and dist <= H.spell_cast_range(me, it, def, id) then
					local sent, sent_ent = H.cast_order(me, id, target, tr_t.pos, true)
					if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, id, sent_ent, target, tr_t.pos, now); return true end
				end
			end
		elseif mname == K.ITEMS.abyssal.menu and not tr_t.linken and not tr_t.lotus then
			local ok, it = H.can_cast_action(me, "abyssal", allow_break_phase)
			if ok and it and dist <= H.spell_cast_range(me, it, K.ITEMS.abyssal, "abyssal") + 15 then
				local sent, sent_ent = H.cast_order(me, "abyssal", target, tr_t.pos, true)
				if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "abyssal", sent_ent, target, tr_t.pos, now); return true end
			end
		elseif mname == K.ITEMS.atos.menu and target_is_tp and not tr_t.immune and not tr_t.linken and not tr_t.lotus then
			local ok, it = H.can_cast_action(me, "atos", allow_break_phase)
			if ok and it and dist <= H.spell_cast_range(me, it, K.ITEMS.atos, "atos") then
				local sent, sent_ent = H.cast_order(me, "atos", target, tr_t.pos, true)
				if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "atos", sent_ent, target, tr_t.pos, now); return true end
			end
		elseif mname == K.ITEMS.gleipnir.menu and target_is_tp and not tr_t.immune then
			local ok, it = H.can_cast_action(me, "gleipnir", allow_break_phase)
			if ok and it and dist <= H.spell_cast_range(me, it, K.ITEMS.gleipnir, "gleipnir") + (K.ITEMS.gleipnir.aoe_edge or 240) then
				local sent, sent_ent, used_pos = H.cast_order(me, "gleipnir", nil, tr_t.pos, true)
				if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "gleipnir", sent_ent, target, used_pos, now); return true end
			end
		elseif mname == K.ITEMS.orchid.menu and (not target_is_tp) and not tr_t.immune and not tr_t.linken and not tr_t.lotus then
			local id = H.can_cast_action(me, "bloodthorn", allow_break_phase) and "bloodthorn" or (H.can_cast_action(me, "orchid", allow_break_phase) and "orchid" or nil)
			if id then
				local it, def = H.get_action_entity(me, id)
				if it and dist <= H.spell_cast_range(me, it, def, id) then
					local sent, sent_ent = H.cast_order(me, id, target, tr_t.pos, true)
					if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, id, sent_ent, target, tr_t.pos, now); return true end
				end
			end
		elseif mname == K.SPELLS.coil.menu and (not tr_t.immune or H.has_coil_bkb_pierce(me))
			and not (tr_t.channel_name and K.NO_COIL_INTERRUPT_CHANNELS[tr_t.channel_name]) then
			local ok, coil = H.can_cast_action(me, "coil", allow_break_phase)
			if ok and coil then
				local c_range, c_rad = H.get_coil_stats(me, coil)
				if dist <= (c_range + c_rad - 20) then
					local sent, sent_ent, used_pos = H.cast_order(me, "coil", nil, H.extend2d(mp, tr_t.pos, math.min(dist, c_range - 10)), true)
					if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "coil", sent_ent, target, used_pos, now); return true end
				end
			end
		end
	end
	return false
end

function H.try_anti_storm_rift(me, mp, now, storm)
	if not ui.auto_rift_storm or not ui.auto_rift_storm:Get() then return false end
	if not me or not mp or not storm or not Entity.IsEntity(storm) then return false end
	if (now - (state.last_storm_rift_at or 0)) < 0.40 then return false end
	if not Entity.IsAlive(storm) or Entity.IsDormant(storm) or Entity.IsSameTeam(me, storm) then return false end
	if NPC.IsIllusion and NPC.IsIllusion(storm) then return false end
	if H.is_hero_channelling(me) or H.is_self_cycloned(me) or H.is_stealth_protected(me, now)
		or H.tick_pending_cast(me, now) or not H.can_issue_auto_order() then
		return false
	end

	-- Strictly wait until Storm Spirit exits Ball Lightning & invulnerability!
	if NPC.HasModifier(storm, "modifier_storm_spirit_ball_lightning")
		or NPC.HasState(storm, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
		or NPC.HasState(storm, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
		or NPC.HasState(storm, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
		or NPC.HasState(storm, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE) then
		return false
	end

	local allow_break = (not ui.keep_phase:Get()) and (state.dodge_phase_until or 0) <= now
	if H.is_phased(me) and not allow_break then return false end
	local ok_r, rift = H.can_cast_action(me, "rift", allow_break)
	if not ok_r or not rift then return false end

	local sp = Entity.GetAbsOrigin(storm)
	if not sp then return false end
	local dist = H.dist2d(mp, sp)
	local r_dist, r_rad = H.get_rift_stats(me, rift)
	local rooted_me = H.is_rooted_or_leashed(me)
	local max_r = rooted_me and (r_rad - 20) or (r_dist + r_rad - 25)
	if dist > max_r then return false end

	local r_dst = rooted_me and mp or H.extend2d(mp, sp, math.min(dist, math.max(0, r_dist - 10)))
	local sent, sent_ent, used_pos = H.cast_order(me, "rift", nil, r_dst, true)
	if sent then
		state.last_storm_rift_at = now
		H.mark_auto_order_tick()
		H.begin_pending_cast(me, "rift", sent_ent, storm, used_pos, now)
		H.dbg("Auto Rift [Anti-Storm]: Waning Rift after Ball Lightning d=" .. tostring(math.floor(dist)))
		return true
	end
	return false
end

function H.run_anti_storm_rift(me, now)
	if not ui.auto_rift_storm or not ui.auto_rift_storm:Get() then return false end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end

	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and H.is_real_enemy_hero(h) then
			local bl = NPC.GetAbility(h, "storm_spirit_ball_lightning")
			if bl then
				local in_ball = NPC.HasModifier(h, "modifier_storm_spirit_ball_lightning")
				local sb = state.storm_ball_units[h]
				if in_ball then
					local sp_b = Entity.GetAbsOrigin(h) or tr.pos
					local cur_d = sp_b and H.dist2d(mp, sp_b) or nil
					if type(sb) ~= "table" then
						sb = { in_ball = true, wait_until = now + 4.5, prev_d = cur_d, prev_t = now }
						state.storm_ball_units[h] = sb
					end
					local dt_b = now - (sb.prev_t or now)
					local closing_spd = (sb.prev_d and cur_d and dt_b > 0.005) and ((sb.prev_d - cur_d) / dt_b) or 0
					local first_ball_face = (sb.prev_d == nil) and (cur_d ~= nil and cur_d <= 950) and H.is_facing_pos(h, mp, 0.45)
					sb.in_ball = true
					sb.wait_until = now + 4.5
					sb.prev_d = cur_d
					sb.prev_t = now
					local trig_ball_d = math.min(1150, 940 + math.max(0, closing_spd) * H.ping())
					if cur_d and cur_d <= trig_ball_d and (closing_spd > 150 or first_ball_face)
						and ui.auto_dodge and ui.auto_dodge:Get()
						and (not H.is_phased(me)) and (not H.is_self_cycloned(me))
						and (not H.is_hero_channelling(me)) and (not H.is_hard_disabled(me, false)) then
						local in_c = (not Input.IsInputCaptured()) and (ui.combo_key:IsDown() or ui.coil_key:IsDown() or ui.poke_key:IsDown())
						local allow_ph = (not in_c) or ui.combo_abilities:Get(K.SPELLS.phase.menu)
						if allow_ph then
							local orc = NPC.GetItem(h, "item_bloodthorn", true)
							if not (orc and (Ability.GetCooldown(orc) or 0) <= 0.15) then
								orc = NPC.GetItem(h, "item_orchid", true)
							end
							local mana_h = NPC.GetMana(h) or 0
							if orc and (Ability.GetCooldown(orc) or 0) <= 0.15 and mana_h >= (Ability.GetManaCost(orc) or 0)
								and (not tr.stunned) and (not tr.is_hex) then
								local eta = math.max(0.05, math.min(0.45, cur_d / math.max(600, closing_spd)))
								if H.trigger_dodge(me, mp, eta, 0.45, "Storm Ball + Orchid d=" .. tostring(math.floor(cur_d)), true, now, true) then
									return true
								end
							end
						end
					end
				elseif Ability.IsInAbilityPhase(bl) then
					local sp_b = Entity.GetAbsOrigin(h) or tr.pos
					local cur_d = sp_b and H.dist2d(mp, sp_b) or nil
					if cur_d and cur_d <= 1500 then
						if type(sb) ~= "table" then
							sb = { in_ball = false, wait_until = now + 2.0, prev_d = cur_d, prev_t = now }
							state.storm_ball_units[h] = sb
						else
							sb.prev_d = cur_d
							sb.prev_t = now
						end
					end
				elseif type(sb) == "table" then
					sb.in_ball = false
					sb.prev_d = nil
					sb.prev_t = nil
					if now > (sb.wait_until or 0) or (tr.pos and H.dist2d(mp, tr.pos) > 1500) then
						state.storm_ball_units[h] = nil
					elseif (not tr.silenced) and (not NPC.IsSilenced(h)) then
						if H.try_anti_storm_rift(me, mp, now, h) then
							return true
						end
					end
				end
			end
		else
			state.storm_ball_units[h] = nil
		end
	end
	return false
end

function H.run_auto_ks(me, now)
	if not ui.auto_ks:Get() then return false end
	local allow_break_phase = (not ui.keep_phase:Get()) and (state.dodge_phase_until or 0) <= now
	if H.is_phased(me) and not allow_break_phase then return false end
	if H.is_hero_channelling(me) or H.tick_pending_cast(me, now) or not H.can_issue_auto_order() then return false end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local enabled_tools = ui.ks_tools:ListEnabled() or {}
	if #enabled_tools == 0 then return false end

	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and not tr.invuln and not tr.out_of_game and not tr.immune
			and tr.pos and H.is_real_enemy_hero(h)
			and not NPC.HasAegis(h) and not H.has_any_mod(h, K.NO_KS_MODS) and not H.has_any_mod(h, K.DMG_REDUCE_MODS) then
			local dist = H.dist2d(mp, tr.pos)
			if dist <= 1500 then
				local hp = Entity.GetHealth(h)
				local regen = (NPC.GetHealthRegen and NPC.GetHealthRegen(h)) or 0
				for i = 1, #enabled_tools do
					local mname = enabled_tools[i]
					if mname == K.SPELLS.rift.menu then
						local ok, rift = H.can_cast_action(me, "rift", allow_break_phase)
						if ok and rift then
							local r_dist, r_rad = H.get_rift_stats(me, rift)
							local rooted_me = H.is_rooted_or_leashed(me)
							local max_r_ks = rooted_me and (r_rad - 25) or (r_dist + r_rad - 30)
							if dist <= max_r_ks then
								local raw = Ability.GetLevelSpecialValueFor(rift, "damage") or 0
								if H.magic_damage_to(me, h, raw) > (hp + regen * 0.2) then
									local pred = H.predict_enemy_pos(h, 0.12 + H.ping(), now) or tr.pos
									local r_dst = rooted_me and mp or H.extend2d(mp, pred, math.min(H.dist2d(mp, pred), r_dist - 10))
									local sent, sent_ent, used_pos = H.cast_order(me, "rift", nil, r_dst, true)
									if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "rift", sent_ent, h, used_pos, now); return true end
								end
							end
						end
					elseif mname == K.ITEMS.dagon.menu and not tr.linken and not tr.lotus then
						local ok, it = H.can_cast_action(me, "dagon", allow_break_phase)
						if ok and it and dist <= H.spell_cast_range(me, it, K.ITEMS.dagon, "dagon") then
							local iname = Ability.GetName(it) or ""
							local lvl = tonumber(iname:match("_(%d)$")) or 1
							if H.magic_damage_to(me, h, K.DAGON_DAMAGE[lvl] or 400) > hp then
								local sent, sent_ent = H.cast_order(me, "dagon", h, tr.pos, true)
								if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "dagon", sent_ent, h, tr.pos, now); return true end
							end
						end
					elseif mname == K.ITEMS.shiva.menu then
						local ok, it = H.can_cast_action(me, "shiva", allow_break_phase)
						if ok and it and dist <= 780 then
							local raw = Ability.GetLevelSpecialValueFor(it, "blast_damage") or 225
							if raw <= 0 then raw = 225 end
							if H.magic_damage_to(me, h, raw) > (hp + regen * (dist / 400)) then
								local sent, sent_ent = H.cast_order(me, "shiva", nil, nil, true)
								if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "shiva", sent_ent, h, mp, now); return true end
							end
						end
					elseif mname == K.ITEMS.ethereal.menu and not tr.linken and not tr.lotus then
						local ok, it = H.can_cast_action(me, "ethereal", allow_break_phase)
						if ok and it and dist <= H.spell_cast_range(me, it, K.ITEMS.ethereal, "ethereal") then
							local raw = H.ethereal_raw_damage(me)
							if H.magic_damage_to(me, h, raw, true) > (hp + regen * (dist / 1100)) then
								local sent, sent_ent = H.cast_order(me, "ethereal", h, tr.pos, true)
								if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "ethereal", sent_ent, h, tr.pos, now); return true end
							end
						end
					elseif mname == K.SPELLS.orb.menu and not state.orb then
						local ok, orb = H.can_cast_action(me, "orb", allow_break_phase)
						if ok and orb and dist <= 1350 then
							local raw = Ability.GetLevelSpecialValueFor(orb, "damage") or 0
							local speed = Ability.GetLevelSpecialValueFor(orb, "orb_speed") or 750
							if speed <= 0 then speed = 750 end
							local eta = 0.12 + (dist / speed)
							if H.magic_damage_to(me, h, raw) > (hp + regen * eta) then
								local pred = H.predict_intercept(me, h, speed, 0.10 + H.ping(), now) or tr.pos
								local cast_pt = H.extend2d(mp, pred, math.min(1300, math.max(550, H.dist2d(mp, pred) + 200)))
								local sent, sent_ent, used_pos = H.cast_order(me, "orb", nil, cast_pt, true)
								if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "orb", sent_ent, h, used_pos, now); return true end
							end
						end
					elseif mname == K.SPELLS.coil.menu then
						local ok, coil = H.can_cast_action(me, "coil", allow_break_phase)
						if ok and coil then
							local c_range, c_rad = H.get_coil_stats(me, coil)
							if dist <= (c_range + c_rad - 20) then
								local raw = Ability.GetLevelSpecialValueFor(coil, "coil_initial_damage") or 0
								if raw <= 0 then raw = Ability.GetLevelSpecialValueFor(coil, "damage") or 0 end
								if raw > 0 and H.magic_damage_to(me, h, raw) > (hp + regen * 0.2) then
									local pred = H.predict_enemy_pos(h, 0.12 + H.ping(), now) or tr.pos
									local sent, sent_ent, used_pos = H.cast_order(me, "coil", nil, H.extend2d(mp, pred, math.min(H.dist2d(mp, pred), c_range - 10)), true)
									if sent then H.mark_auto_order_tick(); H.begin_pending_cast(me, "coil", sent_ent, h, used_pos, now); return true end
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

function H.run_orb_helper(me, now)
	if state.fountain_jaunt ~= nil then return false end
	if H.tick_pending_cast(me, now) then return false end
	if H.is_stealth_protected(me, now) then return false end
	if H.is_phased(me) and (state.dodge_phase_until or 0) > now then return false end
	if not state.orb then return false end
	if now < (state.auto_coil_escape_until or 0) and state.orb.is_escape then return false end
	local ok_j, jaunt = H.can_cast_action(me, "jaunt", true)
	if not ok_j or not jaunt then return false end

	local rem = H.orb_remaining_time(now)
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end

	if state.orb.is_escape and (ui.orb_auto_jaunt_expire:Get() or ui.escape_auto_jaunt:Get()) and rem > 0 and rem <= 0.28 then
		local esc_safe = true
		if state.orb.pos then
			local closest_me, closest_orb = math.huge, math.huge
			for _, tr in pairs(state.enemies) do
				if tr.alive and not tr.dormant and tr.pos then
					local dm = H.dist2d(mp, tr.pos)
					local dorb = H.dist2d(state.orb.pos, tr.pos)
					if dm < closest_me then closest_me = dm end
					if dorb < closest_orb then closest_orb = dorb end
				end
			end
			if closest_orb < 380 and closest_orb < closest_me then
				esc_safe = false
			end
		end
		if esc_safe then
			local sent, sent_ent = H.cast_order(me, "jaunt", nil, nil, true)
			if sent then
				H.begin_pending_cast(me, "jaunt", sent_ent, nil, nil, now)
				H.dbg("Orb Helper: Auto Jaunt before Escape Orb expires")
				return true
			end
		end
	end

	if state.orb.is_manual and ui.orb_auto_jaunt_manual:Get() and rem > 0 and rem <= 0.28 and state.orb.pos and mp then
		local orb_safe = true
		for _, tr in pairs(state.enemies) do
			if tr.alive and not tr.dormant and tr.pos and H.dist2d(state.orb.pos, tr.pos) < 420 then
				orb_safe = false
				break
			end
		end
		if orb_safe and H.dist2d(mp, state.orb.pos) >= 400 then
			local sent, sent_ent = H.cast_order(me, "jaunt", nil, nil, true)
			if sent then
				H.begin_pending_cast(me, "jaunt", sent_ent, nil, nil, now)
				H.dbg("Orb Helper: Auto Jaunt before Manual Orb expires")
				return true
			end
		end
	end

	if ui.orb_auto_jaunt_low:Get() and (not state.orb.is_manual) and H.hp_pct(me) <= (ui.orb_panic_hp:Get() or 35) and state.orb.pos then
		local danger_here = false
		local orb_safe = true
		for _, tr in pairs(state.enemies) do
			if tr.alive and not tr.dormant and tr.pos then
				if H.dist2d(mp, tr.pos) <= 650 then danger_here = true end
				if H.dist2d(state.orb.pos, tr.pos) < 400 then orb_safe = false end
			end
		end
		if danger_here and orb_safe and H.dist2d(mp, state.orb.pos) >= 450 then
			local sent, sent_ent = H.cast_order(me, "jaunt", nil, nil, true)
			if sent then
				H.begin_pending_cast(me, "jaunt", sent_ent, nil, nil, now)
				H.dbg("Orb Helper: Panic Jaunt on low HP!")
				return true
			end
		end
	end
	return false
end

-- Auto Magic Wand / Magic Stick / Holy Locket / Faerie Fire on low HP or before lethal damage
function H.run_auto_wand_faerie(me, now, in_escape)
	if not ui.auto_wand_faerie or not ui.auto_wand_faerie:Get() then return false end
	if (now - (state.last_wand_at or 0)) < 0.25 then return false end
	if H.is_phased(me) or (state.pending_cast and state.pending_cast.id == "phase" and now < state.pending_cast.until_at) or H.is_self_cycloned(me) or H.is_hero_channelling(me) or H.is_stealth_protected(me, now) then return false end
	if H.is_hard_disabled(me, false) or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_MUTED) then
		return false
	end
	if H.queue_len() >= 5 then return false end

	local mp = Entity.GetAbsOrigin(me)
	local hp_pct = H.hp_pct(me)
	local thr = ui.wand_hp_pct:Get() or 22
	local incoming_danger = (next(state.targeted_projs) ~= nil) or (next(state.phase_casts) ~= nil)
	local nearby_enemy = false
	for _, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos and mp and H.dist2d(mp, tr.pos) <= 950 then
			nearby_enemy = true
			break
		end
	end
	if (not nearby_enemy) and (not incoming_danger) and (not in_escape) then return false end

	local phase_ok = H.can_cast_action(me, "phase", false)
	local urgent = (hp_pct <= thr) or ((not phase_ok) and incoming_danger and hp_pct <= (thr + 14))
	if not urgent then return false end

	local mana = NPC.GetMana(me)
	local wand_names = { "item_magic_wand", "item_magic_stick", "item_holy_locket", "item_faerie_fire" }
	for i = 1, #wand_names do
		local it = NPC.GetItem(me, wand_names[i], true)
		if it and Item.IsItemEnabled(it) and (Ability.GetCooldown(it) or 99) <= 0.05 and Ability.IsCastable(it, mana) then
			local charges = Item.RequiresCharges(it) and (Item.GetCurrentCharges(it) or 0) or 1
			if charges > 0 then
				if wand_names[i] == "item_holy_locket" then
					Ability.CastTarget(it, me, false, false, true, K.ORDER_ID)
				else
					Ability.CastNoTarget(it, false, false, true, K.ORDER_ID)
				end
				state.last_wand_at = now
				H.dbg("Auto Save: " .. wand_names[i] .. string.format(" (HP=%d%%)", hp_pct))
				return true
			end
		end
	end
	return false
end

-- Force Dream Coil Break (Force Staff / Hurricane Pike / Psychic Headband / Harpoon -> push/pull past 600u!)
function H.run_auto_coil_break(me, now)
	if not ui.auto_coil_break or not ui.auto_coil_break:Get() then return false end
	if (now - (state.last_coil_break_at or 0)) < 0.25 then return false end
	if H.is_phased(me) or H.is_self_cycloned(me) or H.is_hero_channelling(me) or H.tick_pending_cast(me, now) then return false end
	if not H.can_issue_auto_order() then return false end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local anchor = (state.coil_cast_pos and (now - (state.coil_cast_at or 0)) <= 7.0) and state.coil_cast_pos or nil
	if not anchor then return false end

	local tools = { "caduceus", "force_staff", "hurricane_pike", "psychic_headband", "harpoon" }
	for h, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.is_coiled and tr.pos and H.is_real_enemy_hero(h)
			and H.dist2d(anchor, tr.pos) <= 650
			and not tr.invuln and not tr.out_of_game and not tr.immune and not tr.linken and not tr.lotus then
			local d_me = H.dist2d(mp, tr.pos)
			for i = 1, #tools do
				local id = tools[i]
				local ok, ent, def = H.can_cast_action(me, id, false)
				if ok and ent and def then
					local r = H.spell_cast_range(me, ent, def, id)
					if d_me <= (r + 10) then
						local will_break = false
						if id == "force_staff" or id == "caduceus" then
							local efwd = H.get_forward(h)
							if efwd then
								local end_p = Vector(tr.pos.x + efwd.x * 600, tr.pos.y + efwd.y * 600, tr.pos.z)
								will_break = H.dist2d(anchor, end_p) > 615
							end
						elseif id == "hurricane_pike" then
							-- Hurricane Pike on enemy pushes them 450u directly AWAY from Puck (works in normal Root)
							local end_p = H.extend2d(mp, tr.pos, d_me + 450)
							will_break = H.dist2d(anchor, end_p) > 615
						elseif id == "psychic_headband" then
							local end_p = H.extend2d(mp, tr.pos, d_me + 400)
							will_break = H.dist2d(anchor, end_p) > 615
						elseif id == "harpoon" then
							-- Harpoon pulls target toward Puck (~350u pull, stopping ~150u from Puck)
							local pull_d = math.min(350, math.max(0, d_me - 150))
							local end_p = H.extend2d(tr.pos, mp, pull_d)
							will_break = H.dist2d(anchor, end_p) > 615
						end
						if will_break then
							local sent, sent_ent = H.cast_order(me, id, h, tr.pos, true)
							if sent then
								H.mark_auto_order_tick()
								state.last_coil_break_at = now
								H.begin_pending_cast(me, id, sent_ent, h, tr.pos, now, false)
								H.dbg("Auto Coil Break: " .. id)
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

-- Safe Split-Push / Wave Clear (Approach wave/cursor -> Safe Retreat Orb -> Safe-Edge Waning Rift -> Phase Shift if danger -> Safe Ethereal Jaunt out!)
function H.run_wave_clear(me, now)
	if H.tick_pending_cast(me, now) then return true end
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return false end
	local my_team = Entity.GetTeamNum(me)
	local fpos = H.get_fountain_pos(me)
	local enemy_fountain = (my_team == Enum.TeamNum.TEAM_RADIANT) and K.FOUNTAIN_DIRE or K.FOUNTAIN_RADIANT

	-- Check nearby enemy heroes for safety
	local enemy_near = false
	for _, tr in pairs(state.enemies) do
		if tr.alive and not tr.dormant and tr.pos and H.dist2d(mp, tr.pos) <= 950 then
			enemy_near = true
			break
		end
	end

	-- Find enemy lane creeps (fallback: neutral/other enemy creeps) within 1400u AND enemy towers within 2600u (0.10s cached)
	local wave_pos = state.wave_cache_pos
	local enemy_towers = state.wave_cache_towers or {}
	if now < (state.wave_cache_at or 0) or (now - (state.wave_cache_at or 0)) >= 0.10 then
		state.wave_cache_at = now
		local lane_creeps = {}
		local other_creeps = {}
		local towers = {}
		for _, u in ipairs(NPCs.GetAll() or {}) do
			if u and Entity.IsAlive(u) and not Entity.IsDormant(u) and Entity.GetTeamNum(u) ~= my_team then
				local up = Entity.GetAbsOrigin(u)
				if up then
					if NPC.IsTower and NPC.IsTower(u) then
						if H.dist2d(mp, up) <= 2600 then
							towers[#towers + 1] = H.copy_vec(up)
						end
					elseif NPC.IsLaneCreep and NPC.IsLaneCreep(u) then
						if H.dist2d(mp, up) <= 1400 then
							lane_creeps[#lane_creeps + 1] = H.copy_vec(up)
						end
					elseif NPC.IsCreep and NPC.IsCreep(u) and not Entity.IsHero(u) and not NPC.IsStructure(u) and not NPC.IsCourier(u) then
						if H.dist2d(mp, up) <= 1200 then
							other_creeps[#other_creeps + 1] = H.copy_vec(up)
						end
					end
				end
			end
		end
		local creeps = (#lane_creeps > 0) and lane_creeps or other_creeps
		local best_c, best_n = nil, 0
		for i = 1, #creeps do
			local p = creeps[i]
			local sx, sy, n = p.x, p.y, 1
			for j = 1, #creeps do
				if i ~= j and H.dist2d(p, creeps[j]) <= 450 then
					sx = sx + creeps[j].x
					sy = sy + creeps[j].y
					n = n + 1
				end
			end
			if n > best_n or (n == best_n and best_c and H.dist2d(mp, p) < H.dist2d(mp, best_c)) then
				best_n = n
				best_c = Vector(sx / n, sy / n, p.z)
			end
		end
		wave_pos = best_c
		enemy_towers = towers
		state.wave_cache_pos = wave_pos
		state.wave_cache_towers = enemy_towers
	end

	local function is_near_enemy_tower(pt, margin)
		if not pt then return false end
		local rad = margin or 850
		if enemy_fountain and H.dist2d(pt, enemy_fountain) <= 1350 then
			return true
		end
		for i = 1, #enemy_towers do
			if H.dist2d(pt, enemy_towers[i]) <= rad then
				return true
			end
		end
		return false
	end

	local function is_point_safe_from_enemies(pt, hero_rad, tower_rad)
		if not pt then return false end
		if is_near_enemy_tower(pt, tower_rad or 850) then
			return false
		end
		local hr = hero_rad or 480
		for _, tr in pairs(state.enemies) do
			if tr.alive and not tr.dormant and tr.pos and H.dist2d(pt, tr.pos) <= hr then
				return false
			end
		end
		return true
	end

	-- Resolve guaranteed SAFE retreat direction for Illusory Orb (never fire retreat Orb toward an enemy tower!)
	local safe_pos = H.get_escape_target_pos(me) or fpos
	if ui.escape_dir:Get() == 1 then
		local test_retreat = H.extend2d(mp, safe_pos, 950)
		local cursor_on_wave = wave_pos ~= nil and H.dist2d(safe_pos, wave_pos) <= 550
		if cursor_on_wave or is_near_enemy_tower(test_retreat, 880) or (H.dist2d(test_retreat, fpos) > H.dist2d(mp, fpos) + 250) then
			safe_pos = fpos
		end
	elseif is_near_enemy_tower(H.extend2d(mp, safe_pos, 950), 880) then
		safe_pos = fpos
	end

	local in_tower_range = is_near_enemy_tower(mp, 780)
	local ok_jaunt, jaunt = H.can_cast_action(me, "jaunt", true)
	local ok_rift, rift = H.can_cast_action(me, "rift", false)
	local ok_orb, orb = H.can_cast_action(me, "orb", false)
	local r_dist, r_rad = H.get_rift_stats(me, rift or H.get_action_entity(me, "rift"))
	local rooted_me = H.is_rooted_or_leashed(me)
	local rift_reach = rooted_me and (r_rad - 25) or (r_dist + r_rad - 40)
	local wd = wave_pos and H.dist2d(mp, wave_pos) or math.huge
	local orb_rem = H.orb_remaining_time(now)
	local orb_dist = (state.orb and state.orb.pos) and H.dist2d(mp, state.orb.pos) or 0

	-- Distinguish (1) retreat Orb flying away (immediately true right after launch so Rift isn't blocked!) vs (2) verified safe Jaunt landing point
	local wave_orb_retreating = false
	local orb_jaunt_safe = false
	if state.orb and state.orb.pos then
		if state.orb.is_wave_clear then
			wave_orb_retreating = true
		elseif state.orb.velocity then
			local vx, vy, vl = H.norm2d(state.orb.velocity.x, state.orb.velocity.y)
			local sx, sy, sl = H.norm2d(safe_pos.x - mp.x, safe_pos.y - mp.y)
			if vl > 10 and sl > 10 and (vx * sx + vy * sy) > 0.25 then
				wave_orb_retreating = true
			end
		end
		local orb_pt_clear = is_point_safe_from_enemies(state.orb.pos, 450, 850)
		local closer_to_safety = H.dist2d(state.orb.pos, safe_pos) < (H.dist2d(mp, safe_pos) - 100)
		orb_jaunt_safe = orb_pt_clear and (closer_to_safety or (wave_orb_retreating and orb_dist >= 550))
	end

	-- Inside Phase Shift: hold if dodging a threat; otherwise Jaunt out ONLY onto a verified safe retreat Orb!
	if H.is_phased(me) then
		if (state.dodge_phase_until or 0) > now then
			return true
		end
		if state.orb and orb_jaunt_safe and ok_jaunt and jaunt and (orb_rem <= 0.35 or orb_dist >= 800 or H.phase_remaining(me) <= 0.28) then
			local sent, sent_ent = H.cast_order(me, "jaunt", nil, nil, true)
			if sent then
				H.begin_pending_cast(me, "jaunt", sent_ent, nil, nil, now, false)
				H.dbg("Wave Clear: Phase -> Safe Ethereal Jaunt out!")
				return true
			end
		end
		return true
	end

	-- Step 1: Launch safe retreat Illusory Orb ONLY once we are in Rift range of the wave (or if Rift is on CD & wave is near)
	local ready_for_orb = wave_pos ~= nil and (wd <= (rift_reach + 35) or (not ok_rift and wd <= 950))
	if (not state.orb) and ok_orb and orb and ready_for_orb then
		local sx, sy, sl = H.norm2d(safe_pos.x - mp.x, safe_pos.y - mp.y)
		if sl < 1 then sx, sy = 1, 0 end

		-- Pick best safe retreat vector (avoiding enemy towers and heroes along the flight path)
		local orb_pt = H.extend2d(mp, safe_pos, 1300)
		if not is_point_safe_from_enemies(orb_pt, 480, 880) then
			local cand_angles = { 0.45, -0.45, 0.90, -0.90, 1.35, -1.35 }
			for i = 1, #cand_angles do
				local a = cand_angles[i]
				local ca, sa = math.cos(a), math.sin(a)
				local rx, ry = sx * ca - sy * sa, sx * sa + sy * ca
				local cpt = Vector(mp.x + rx * 1300, mp.y + ry * 1300, H.ground_z(mp.x + rx * 1300, mp.y + ry * 1300, mp.z))
				if is_point_safe_from_enemies(cpt, 480, 880) then
					orb_pt = cpt
					break
				end
			end
		end

		-- Bonus: if creep wave lies along our safe retreat path AND endpoint is completely clear of enemy towers/heroes, clip the wave too!
		local wx, wy, wl = H.norm2d(wave_pos.x - mp.x, wave_pos.y - mp.y)
		if wl > 10 and (wx * sx + wy * sy) >= 0.45 then
			local wave_exit_pt = H.extend2d(mp, wave_pos, 1300)
			if is_point_safe_from_enemies(wave_exit_pt, 480, 880) and H.dist2d(wave_exit_pt, safe_pos) < H.dist2d(mp, safe_pos) then
				orb_pt = wave_exit_pt
			end
		end

		local sent, sent_ent, used_pos = H.cast_order(me, "orb", nil, orb_pt, true)
		if sent then
			state.wave_clear_orb_thrown_at = now
			state.combo_orb_thrown_at = 0
			state.escape_orb_thrown_at = 0
			H.begin_pending_cast(me, "orb", sent_ent, nil, used_pos, now, false)
			H.dbg("Wave Clear: Safe Retreat Orb launched!")
			return true
		end
	end

	-- Step 2: Waning Rift on the SAFE edge of the creep wave (hits creeps while staying on the safe side; allowed near tower once retreat Orb is flying!)
	if ok_rift and rift and wave_pos and wd <= rift_reach then
		local r_pt = rooted_me and mp or nil
		if not rooted_me then
			local offset_r = math.min(260, math.max(80, r_rad - 65))
			local ideal_pt = H.extend2d(wave_pos, safe_pos, offset_r)
			r_pt = (H.dist2d(mp, ideal_pt) <= (r_dist - 10))
				and ideal_pt
				or H.extend2d(mp, ideal_pt, r_dist - 10)
			r_pt = H.find_traversable_near(mp, r_pt, r_dist)
			-- Ensure chosen Rift landing actually hits the creep wave center
			if (not r_pt) or H.dist2d(r_pt, wave_pos) > (r_rad - 25) then
				r_pt = (wd <= r_dist - 10) and wave_pos or H.extend2d(mp, wave_pos, r_dist - 10)
				r_pt = H.find_traversable_near(mp, r_pt, r_dist)
			end
		end
		-- Safe to Rift if landing isn't under an enemy tower OR our retreat Orb is already flying away!
		if r_pt and ((not is_near_enemy_tower(r_pt, 780)) or wave_orb_retreating) then
			local sent, sent_ent, used_pos = H.cast_order(me, "rift", nil, r_pt, true)
			if sent then
				H.begin_pending_cast(me, "rift", sent_ent, nil, used_pos, now, false)
				H.dbg("Wave Clear: Safe-Edge Waning Rift on wave!")
				return true
			end
		end
	end

	-- Step 3: Retreat Orb is flying & Rift already used -> Phase Shift if tower/enemy near, then Ethereal Jaunt cleanly back to safety!
	if state.orb and ok_jaunt and jaunt then
		if (enemy_near or in_tower_range) and (not ok_rift) then
			local ok_p, phase = H.can_cast_action(me, "phase", false)
			if ok_p and phase and orb_dist < 750 and orb_rem > 0.50 then
				local sent, sent_ent = H.cast_order(me, "phase", nil, nil, true)
				if sent then
					H.begin_pending_cast(me, "phase", sent_ent, nil, nil, now, false)
					H.dbg("Wave Clear: Phase Shift safety stall!")
					return true
				end
			end
		end
		if orb_jaunt_safe and (((not ok_rift) and orb_dist >= 650) or orb_rem <= 0.35) then
			local sent, sent_ent = H.cast_order(me, "jaunt", nil, nil, true)
			if sent then
				H.begin_pending_cast(me, "jaunt", sent_ent, nil, nil, now, false)
				H.dbg("Wave Clear: Safe Ethereal Jaunt out!")
				return true
			end
		end
	end

	-- Step 4: Smooth movement — walk up to the safe edge of the wave to clear it, or follow cursor (NEVER randomly run back to fountain!)
	if now - state.last_move_at >= 0.12 and H.queue_len() < 2 then
		local dst = nil
		if wave_pos and (ok_rift or (ok_orb and not state.orb)) then
			local approach_pt = H.extend2d(wave_pos, safe_pos, math.min(240, math.max(80, r_rad - 85)))
			if (not is_near_enemy_tower(approach_pt, 780)) or ok_orb or wave_orb_retreating then
				dst = approach_pt
			else
				dst = Input.GetWorldCursorPos()
			end
		elseif state.orb and wave_orb_retreating and (not ok_rift) and (enemy_near or in_tower_range) then
			dst = safe_pos
		else
			dst = Input.GetWorldCursorPos()
		end
		if dst then
			NPC.MoveTo(me, dst, false, false, false, false, K.ORDER_ID, false)
			state.last_move_at = now
		end
	end
	return true
end

-- ============================================================================
-- Rendering, World Visuals & Inventory On/Off Badges
-- ============================================================================
function R.ensure_fonts()
	if R.fonts_loaded then return end
	R.font_n = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	R.font_b = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
	R.font_panel = Render.LoadFont("MuseoSansEx", Enum.FontCreate.FONTFLAG_ANTIALIAS, 500)
	if not R.font_n or R.font_n == 0 then
		R.font_n = R.font_b
	end
	if not R.font_panel or R.font_panel == 0 then
		R.font_panel = R.font_b
	end
	R.font_icon = Render.LoadFont("FontAwesome", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	if not R.font_icon or R.font_icon == 0 then
		R.font_icon = R.font_b
	end
	if Render.LoadImage then
		R.hero_img = Render.LoadImage(K.HERO_ICON)
		R.coil_img = Render.LoadImage(K.SPELLS.coil.icon)
		R.orb_img = Render.LoadImage(K.SPELLS.orb.icon)
		R.phase_img = Render.LoadImage(K.SPELLS.phase.icon)
		R.tp_img = Render.LoadImage("panorama/images/items/tpscroll_png.vtex_c")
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
			primary = s.primary or Color(117, 240, 255, 255),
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

-- Exact invoker_pro.lua clickable On/Off badges on Dota's 6 inventory slots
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
				if not info and iname ~= "" then
					local low = iname:lower()
					if low:find("crella", 1, true) or low:find("crozier", 1, true) then
						info = { id = "crellas_crozier", def = K.ITEMS.crellas_crozier, kind = "def" }
						K.HUD_ITEM_MAP[iname] = info
					elseif low:find("caduceus", 1, true) then
						info = { id = "caduceus", def = K.ITEMS.caduceus, kind = "off" }
						K.HUD_ITEM_MAP[iname] = info
					end
				end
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
	local on_lbl = L("pkp_badge_on")
	local off_lbl = L("pkp_badge_off")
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
				if ctrl_down then
					R.badge_hits[#R.badge_hits + 1] = { x = b.x, y = b.y, w = b.w, h = b.h, id = info.id, kind = info.kind }
				end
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

-- Fast clipped 3D ground ring: off-screen pre-cull, zero World.GetGroundZ raycasts, cached cos/sin LUT & minimap clip!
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
		if n_run >= 2 then
			Render.PolyLine(run, color, thickness or 2.0)
		end
		if n_run > 0 then
			run = {}
			n_run = 0
		end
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

function R.draw_clipped_world_path(pts, color, thickness, scr, now)
	if not pts or #pts < 2 then return end
	local mr = scr and R.refresh_minimap_rect(scr, now or H.now()) or nil
	local sx_max = scr and (scr.x + 8) or 1e9
	local sy_max = scr and (scr.y + 8) or 1e9
	local run = {}
	local n_run = 0
	local function flush()
		if n_run >= 2 then
			Render.PolyLine(run, color, thickness or 1.6)
		end
		if n_run > 0 then
			run = {}
			n_run = 0
		end
	end
	for i = 1, #pts do
		local w = pts[i]
		if w then
			local sp, vis = Render.WorldToScreen(w)
			if vis and sp.x >= -8 and sp.x <= sx_max and sp.y >= -8 and sp.y <= sy_max
				and not (mr and sp.x >= mr.x0 and sp.x <= mr.x1 and sp.y >= mr.y0 and sp.y <= mr.y1) then
				n_run = n_run + 1
				run[n_run] = sp
			else
				flush()
			end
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

function H.check_builtin_puck_conflict(now)
	if (now - (state.builtin_puck_chk_at or -99)) < 0.25 then
		return state.builtin_puck_conflict == true
	end
	state.builtin_puck_chk_at = now
	if (not state.builtin_puck_widget) and Menu and type(Menu.Find) == "function" then
		state.builtin_puck_widget =
			Menu.Find("Heroes", "Hero List", "Puck", "Main Settings", "Hero Settings", "Enable")
			or Menu.Find("Heroes", "Hero List", "Puck", "Main Settings", "Main", "Enable")
			or Menu.Find("Heroes", "Hero List", "Puck", "Main", "Hero Settings", "Enable")
			or Menu.Find("Heroes", "Hero List", "Puck", "Main Settings", "Hero Settings", "Включить")
	end
	local on = false
	local w = state.builtin_puck_widget
	if w ~= nil and type(w.Get) == "function" then
		local val = w:Get()
		on = (val == true)
	end
	state.builtin_puck_conflict = on
	return on
end

function R.draw_builtin_warning(scr, now)
	H.check_builtin_puck_conflict(now)
	if state.builtin_puck_conflict ~= true then return end
	local f = R.font_b or R.font_panel
	if not f then return end

	local main_txt = L("pkp_builtin_warn")
	local sub_txt = L("pkp_builtin_warn_sub")
	local box_w = math.max(520, math.floor(scr.x * 0.54))
	local fs1 = math.max(36, math.floor(scr.y * 0.052))
	local s1 = Render.TextSize(f, fs1, main_txt)
	if s1.x > (box_w - 48) then
		fs1 = math.max(22, math.floor(fs1 * ((box_w - 48) / math.max(1, s1.x))))
		s1 = Render.TextSize(f, fs1, main_txt)
	end
	local fs2 = math.max(18, math.floor(scr.y * 0.022))
	local s2 = Render.TextSize(f, fs2, sub_txt)
	if s2.x > (box_w - 48) then
		fs2 = math.max(13, math.floor(fs2 * ((box_w - 48) / math.max(1, s2.x))))
		s2 = Render.TextSize(f, fs2, sub_txt)
	end

	local box_h = math.max(math.floor(scr.y * 0.22), s1.y + s2.y + 64)
	local bx = math.floor((scr.x - box_w) * 0.5)
	local by = math.floor(scr.y * 0.36 - box_h * 0.5)
	local pulse = 0.5 + 0.5 * math.sin((os.clock() or 0) * 6.0)
	local border_a = math.floor(185 + 70 * pulse)

	Render.FilledRect(Vec2(bx, by), Vec2(bx + box_w, by + box_h), Color(24, 5, 8, 232), 14)
	Render.Rect(Vec2(bx, by), Vec2(bx + box_w, by + box_h), Color(255, 48, 56, border_a), 14, Enum.DrawFlags.None, 3.0)

	local cy = by + math.floor((box_h - (s1.y + s2.y + 14)) * 0.5)
	local x1 = math.floor((scr.x - s1.x) * 0.5)
	Render.Text(f, fs1, main_txt, Vec2(x1 + 3, cy + 3), Color(0, 0, 0, 235))
	Render.Text(f, fs1, main_txt, Vec2(x1, cy), Color(255, 58, 58, 255))

	local x2 = math.floor((scr.x - s2.x) * 0.5)
	local y2 = cy + s1.y + 14
	Render.Text(f, fs2, sub_txt, Vec2(x2 + 1, y2 + 1), Color(0, 0, 0, 210))
	Render.Text(f, fs2, sub_txt, Vec2(x2, y2), Color(255, 205, 205, 245))
end

function R.draw_world_visuals(me, scr, now)
	local mp = Entity.GetAbsOrigin(me)
	if not mp then return end
	local vis_master = ui.vis_enable and ui.vis_enable:Get() == true
	local pulse = 0.5 + 0.5 * math.sin((os.clock() or 0) * 5.2)

	-- 0. Live Fountain-Jaunt Countdown Pill (always visible while Fountain-Jaunt is active!)
	if state.fountain_jaunt then
		local fj = state.fountain_jaunt
		local rem = state.orb and H.orb_remaining_time(now)
			or (((fj.orb_cast_at or 0) > 0) and math.max(0, (fj.orb_cast_at + (fj.orb_max_life or (fj.orb_is_curved and 4.95 or 3.55))) - now) or 0)
		local urgent = rem <= 0.55
		local is_refill = fj.stage == "refill"
		local fj_col = urgent and Color(255, 96, 108, 245)
			or (is_refill and Color(102, 245, 168, 245) or Color(117, 240, 255, 245))
		local lbl = is_refill and L("pkp_hud_fj_refill") or L("pkp_hud_fj_tp")
		local t_txt = state.orb and string.format("%.2fs", rem) or "JAUNT"
		local h_sp, h_vis = Render.WorldToScreen(Vector(mp.x, mp.y, mp.z + 170))
		if h_vis and not R.is_in_minimap(h_sp, scr, now) then
			R.draw_world_pill(h_sp.x, h_sp.y, lbl, fj_col, R.tp_img or R.orb_img, t_txt, fj_col)
		elseif scr then
			R.draw_world_pill(scr.x * 0.5, scr.y * 0.14, lbl, fj_col, R.tp_img or R.orb_img, t_txt, fj_col)
		end
	end

	if vis_master then
		-- 1. Best Dream Coil Spot (uses Min Enemies directly from Auto Usage -> Auto Dream Coil!)
		if ui.vis_coil_best:Get() and state.best_coil then
			local coil_ab = H.get_action_entity(me, "coil")
			local coil_ready = coil_ab and Ability.GetLevel(coil_ab) > 0 and (Ability.GetCooldown(coil_ab) or 99) <= 1.5
			local min_coil = (ui.auto_coil_min and ui.auto_coil_min:Get()) or 3
			local bc = state.best_coil
			if coil_ready and bc.count >= min_coil and bc.pos then
				local col = ui.vis_coil_color:Get() or Color(120, 210, 255, 220)
				local rad = bc.c_rad or 375
				-- Soft outer glow + crisp main ring + subtle pulsing inner ring (optimized segment counts!)
				R.draw_world_ring(bc.pos, rad + 6, Color(col.r, col.g, col.b, math.floor(45 + 35 * pulse)), 4.5, 32, 8, scr, now)
				R.draw_world_ring(bc.pos, rad, Color(col.r, col.g, col.b, 225), 2.0, 32, 10, scr, now)
				R.draw_world_ring(bc.pos, rad * (0.42 + 0.05 * pulse), Color(col.r, col.g, col.b, 85), 1.3, 22, 10, scr, now)

				local c_sp, c_vis = Render.WorldToScreen(Vector(bc.pos.x, bc.pos.y, bc.pos.z + 12))
				if c_vis and not R.is_in_minimap(c_sp, scr, now) then
					for i = 1, #bc.targets do
						local t = bc.targets[i]
						if t and Entity.IsAlive(t) and not Entity.IsDormant(t) then
							local tpos = Entity.GetAbsOrigin(t)
							if tpos then
								local tp, tvis = Render.WorldToScreen(Vector(tpos.x, tpos.y, tpos.z + 12))
								if tvis and not R.is_in_minimap(tp, scr, now) then
									Render.Line(c_sp, tp, Color(col.r, col.g, col.b, 65), 3.6)
									Render.Line(c_sp, tp, Color(col.r, col.g, col.b, 200), 1.5)
								end
							end
						end
					end
					local sub = bc.needs_blink and L("pkp_hud_coil_blink") or L("pkp_hud_coil_ready")
					local scol = bc.needs_blink and Color(255, 198, 92, 245) or Color(102, 245, 168, 245)
					R.draw_world_pill(c_sp.x, c_sp.y - 26, "COIL x" .. tostring(bc.count), col, R.coil_img, sub, scol)
				end
			end
		end

		-- 2. Live Illusory Orb Tracker (True Path/Curveball + Endpoint + Aligned Ground Ring + Smooth Timer Pill)
		if ui.vis_orb:Get() and state.orb and state.orb.pos then
			local rem = H.orb_remaining_time(now)
			local max_life = math.max(0.1, state.orb.max_life or 2.6)
			local frac = H.clamp(rem / max_life, 0, 1)
			local urgent = rem <= 0.55
			local o_col = urgent and Color(255, 108, 108, 240)
				or (state.orb.is_escape and Color(100, 245, 175, 235) or Color(117, 240, 255, 235))

			local raw_pos = state.orb.pos
			local o_pos = raw_pos
			local vis_dt = (rem > 0 and state.orb.velocity) and H.clamp(now - (state.orb.pos_at or state.orb.cast_time or now), 0, 0.045) or 0
			if vis_dt > 0.001 and state.orb.velocity then
				o_pos = Vector(raw_pos.x + state.orb.velocity.x * vis_dt, raw_pos.y + state.orb.velocity.y * vis_dt, raw_pos.z)
			end
			local gz = H.ground_z(o_pos.x, o_pos.y, mp.z)
			local orb_anchor = Vector(o_pos.x, o_pos.y, gz + 14)
			local o_sp, o_vis = Render.WorldToScreen(orb_anchor)
			o_vis = o_vis and not R.is_in_minimap(o_sp, scr, now)

			-- Flown trajectory (live Curveball trail or straight origin -> Orb along terrain)
			local orig = state.orb.origin
			if orig then
				local flew = {}
				if state.orb.trail and #state.orb.trail >= 2 then
					for i = 1, #state.orb.trail do
						local tp = state.orb.trail[i]
						local tz = H.ground_z(tp.x, tp.y, gz)
						flew[#flew + 1] = Vector(tp.x, tp.y, tz + 12)
					end
					flew[#flew + 1] = Vector(o_pos.x, o_pos.y, gz + 12)
				elseif (not state.orb.is_curveball) or H.dist2d(orig, o_pos) <= 220 then
					local oz0 = H.ground_z(orig.x, orig.y, gz)
					flew[1] = Vector(orig.x, orig.y, oz0 + 12)
					flew[2] = Vector((orig.x + o_pos.x) * 0.5, (orig.y + o_pos.y) * 0.5, H.ground_z((orig.x + o_pos.x) * 0.5, (orig.y + o_pos.y) * 0.5, gz) + 12)
					flew[3] = Vector(o_pos.x, o_pos.y, gz + 12)
				end
				if #flew >= 2 then
					R.draw_clipped_world_path(flew, Color(o_col.r, o_col.g, o_col.b, 55), 3.6, scr, now)
					R.draw_clipped_world_path(flew, Color(o_col.r, o_col.g, o_col.b, 180), 1.6, scr, now)
				end
			end

			-- Projected remaining trajectory & endpoint (supports straight Orb + live angular-rate Curveball!)
			local end_pt = nil
			local proj = { Vector(o_pos.x, o_pos.y, gz + 12) }
			if state.orb.is_curveball and (state.orb.velocity or state.orb.init_velocity) and rem > 0.05 then
				local vel = state.orb.velocity or state.orb.init_velocity
				local vx, vy, vl = H.norm2d(vel.x, vel.y)
				if vl > 10 then
					local cur_ang = H.atan2(vy, vx)
					local spd = H.clamp(vl, 450, 1050)
					local elapsed = math.max(0.05, now - (state.orb.cast_time or now))
					local omega = 0
					if state.orb.init_velocity and elapsed >= 0.16 then
						local iv = state.orb.init_velocity
						local ivx, ivy, ivl = H.norm2d(iv.x, iv.y)
						if ivl > 10 then
							local init_ang = H.atan2(ivy, ivx)
							local d_ang = H.atan2(math.sin(cur_ang - init_ang), math.cos(cur_ang - init_ang))
							if math.abs(d_ang) >= 0.04 then
								omega = H.clamp(d_ang / elapsed, -1.35, 1.35)
							end
						end
					end
					if omega == 0 and state.orb.curve_end and orig then
						local iv = state.orb.init_velocity or vel
						local ivx, ivy, ivl = H.norm2d(iv.x, iv.y)
						if ivl > 10 then
							local cross = ivx * (state.orb.curve_end.y - orig.y) - ivy * (state.orb.curve_end.x - orig.x)
							omega = (cross >= 0) and 0.68 or -0.68
						end
					end
					local proj_t = math.min(rem, 1.65)
					local steps = 8
					local step_dt = proj_t / steps
					local px, py = o_pos.x, o_pos.y
					local ang = cur_ang
					for _ = 1, steps do
						ang = ang + omega * (step_dt * 0.5)
						px = px + math.cos(ang) * spd * step_dt
						py = py + math.sin(ang) * spd * step_dt
						ang = ang + omega * (step_dt * 0.5)
						proj[#proj + 1] = Vector(px, py, H.ground_z(px, py, gz) + 12)
					end
					end_pt = proj[#proj]
				end
			elseif (not state.orb.is_curveball) and orig and state.orb.velocity and state.orb.max_dist then
				local vx, vy, vl = H.norm2d(state.orb.velocity.x, state.orb.velocity.y)
				if vl > 10 then
					local eff_d = state.orb.is_combo and math.min(state.orb.max_dist, (state.orb.speed or 750) * (state.orb.max_life or 3.0)) or state.orb.max_dist
					local cur_d = H.dist2d(orig, o_pos)
					if eff_d > cur_d + 25 then
						local steps = 6
						for s = 1, steps do
							local d = cur_d + (eff_d - cur_d) * (s / steps)
							local px = orig.x + vx * d
							local py = orig.y + vy * d
							proj[#proj + 1] = Vector(px, py, H.ground_z(px, py, gz) + 12)
						end
						end_pt = proj[#proj]
					end
				end
			elseif state.orb.velocity and rem > 0.05 then
				local vx, vy, vl = H.norm2d(state.orb.velocity.x, state.orb.velocity.y)
				if vl > 10 then
					local rem_d = math.min(950, (state.orb.speed or 750) * rem)
					for s = 1, 4 do
						local d = rem_d * (s / 4)
						local px = o_pos.x + vx * d
						local py = o_pos.y + vy * d
						proj[#proj + 1] = Vector(px, py, H.ground_z(px, py, gz) + 12)
					end
					end_pt = proj[#proj]
				end
			end
			if #proj >= 2 then
				R.draw_clipped_world_path(proj, Color(o_col.r, o_col.g, o_col.b, 85), 1.3, scr, now)
			end
			if end_pt then
				local e_sp, e_vis = Render.WorldToScreen(end_pt)
				if e_vis and not R.is_in_minimap(e_sp, scr, now) then
					Render.Circle(e_sp, 8, Color(o_col.r, o_col.g, o_col.b, 155), 1.5, 0, 1.0, false, 16)
				end
			end

			R.draw_world_ring(Vector(o_pos.x, o_pos.y, gz), 145, Color(o_col.r, o_col.g, o_col.b, 125), 1.6, 20, 10, scr, now)
			if o_vis then
				Render.Circle(o_sp, 20, Color(0, 0, 0, 145), 4.0, 0, 1.0, false, 28)
				Render.Circle(o_sp, 20, o_col, 2.5, 270, frac, true, 28)
				local tag = state.orb.is_escape and L("pkp_hud_escape_orb") or L("pkp_hud_orb_tag")
				local d_txt = string.format("%.1fs", rem)
				R.draw_world_pill(o_sp.x, o_sp.y - 36, tag, o_col, R.orb_img, d_txt, o_col)
			end
		end

		-- 3. Phase Shift Facing & 0-Turn Blink Helper
		if ui.vis_phase:Get() and H.is_phased(me) then
			local rem = H.phase_remaining(me)
			local fwd = H.get_forward(me) or Vector(1, 0, 0)
			local blink = H.get_action_entity(me, "blink")
			local blink_cd = blink and Ability.GetCooldown(blink) or -1
			local b_ready = blink and blink_cd <= 0
			local arrow_col = b_ready and Color(102, 245, 168, 240) or Color(255, 190, 92, 235)
			local arc_col = Color(204, 132, 255, 245)

			local tip_w = mp + fwd:Scaled(380)
			tip_w = Vector(tip_w.x, tip_w.y, mp.z + 14)
			local s1, v1 = Render.WorldToScreen(Vector(mp.x, mp.y, mp.z + 18))
			local s2, v2 = Render.WorldToScreen(tip_w)
			v1 = v1 and not R.is_in_minimap(s1, scr, now)
			v2 = v2 and not R.is_in_minimap(s2, scr, now)
			if v1 and v2 then
				Render.Line(s1, s2, Color(arrow_col.r, arrow_col.g, arrow_col.b, 70), 6.0)
				Render.Line(s1, s2, arrow_col, 2.6)
				-- Crisp arrowhead
				local adx, ady, alen = H.norm2d(s2.x - s1.x, s2.y - s1.y)
				if alen > 8 then
					local px, py = -ady, adx
					local a1 = Vec2(s2.x - adx * 13 + px * 6, s2.y - ady * 13 + py * 6)
					local a2 = Vec2(s2.x - adx * 13 - px * 6, s2.y - ady * 13 - py * 6)
					Render.Line(s2, a1, arrow_col, 2.4)
					Render.Line(s2, a2, arrow_col, 2.4)
				end
			end
			if v1 then
				local phase_ab = H.get_action_entity(me, "phase")
				local max_d = (phase_ab and Ability.GetLevelSpecialValueFor(phase_ab, "duration")) or 0
				if max_d <= 0 then max_d = 3.25 end
				local frac = H.clamp(rem / math.max(0.1, max_d), 0, 1)
				Render.Circle(s1, 34, Color(0, 0, 0, 145), 5.0, 270, 1.0, true, 40)
				Render.Circle(s1, 34, Color(arc_col.r, arc_col.g, arc_col.b, 70), 6.0, 270, frac, true, 40)
				Render.Circle(s1, 34, arc_col, 2.8, 270, frac, true, 40)
				local sub = nil
				if blink then
					sub = b_ready and L("pkp_hud_blink_ready") or string.format("BLINK %.1fs", blink_cd)
				end
				R.draw_world_pill(s1.x, s1.y + 46, string.format("PHASE %.2fs", rem), arc_col, R.phase_img, sub, arrow_col)
			end
		end

		-- 4. True Dream Coil Break Radius (600u centered on actual Coil Anchor + Danger Tension Lines!)
		if ui.vis_tether:Get() then
			local coiled_list = {}
			local cx, cy, cz = 0, 0, 0
			for h, tr in pairs(state.enemies) do
				if tr.alive and not tr.dormant and tr.is_coiled and tr.pos then
					coiled_list[#coiled_list + 1] = tr
					cx = cx + tr.pos.x
					cy = cy + tr.pos.y
					cz = cz + tr.pos.z
				end
			end
			if #coiled_list > 0 then
				local anchor = nil
				if state.coil_cast_pos and (now - (state.coil_cast_at or 0)) <= 9.5 then
					anchor = state.coil_cast_pos
				else
					anchor = Vector(cx / #coiled_list, cy / #coiled_list, cz / #coiled_list)
				end
				local base_col = Color(210, 122, 255, 190)
				R.draw_world_ring(anchor, 606, Color(210, 122, 255, 50), 4.5, 36, 8, scr, now)
				R.draw_world_ring(anchor, 600, base_col, 2.0, 36, 10, scr, now)
				local a_sp, a_vis = Render.WorldToScreen(Vector(anchor.x, anchor.y, anchor.z + 14))
				a_vis = a_vis and not R.is_in_minimap(a_sp, scr, now)
				if a_vis then
					Render.FilledCircle(a_sp, 5.0, Color(230, 170, 255, 235))
				end
				for i = 1, #coiled_list do
					local tr = coiled_list[i]
					local ed = H.dist2d(anchor, tr.pos)
					local near_break = ed >= 460
					local lcol = near_break and Color(255, 92, 118, 230) or Color(200, 130, 255, 165)
					local e_sp, e_vis = Render.WorldToScreen(Vector(tr.pos.x, tr.pos.y, tr.pos.z + 18))
					if a_vis and e_vis and not R.is_in_minimap(e_sp, scr, now) then
						Render.Line(a_sp, e_sp, lcol, near_break and 2.4 or 1.5)
					end
				end
			end
		end

		-- 4B. Killable Indicator (throttled 0.12s cache for zero FPS impact!)
		if ui.vis_killable and ui.vis_killable:Get() then
			if now >= (state.killable_cache_at or 0) or now < (state.killable_cache_at or 0) - 1.0 then
				state.killable_cache_at = now + 0.12
				local kc = {}
				for h, tr in pairs(state.enemies) do
					if tr.alive and not tr.dormant and tr.pos and H.is_real_enemy_hero(h)
						and H.dist2d(mp, tr.pos) <= 1650 and H.can_magic_kill_now(me, h, tr) then
						kc[h] = true
					end
				end
				state.killable_cache = kc
			end
			local kill_col = Color(255, 86, 108, 245)
			local k_lbl = L("pkp_hud_killable")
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

		-- 4B-2. Aegis / Wraith King Reincarnation Re-Engage Countdown Pill
		if ui.reengage_timer and ui.reengage_timer:Get() and next(state.reincarnations) ~= nil then
			local r_col = Color(255, 210, 96, 245)
			for _, rec in pairs(state.reincarnations) do
				local rem = (rec.finish_at or 0) - now
				if rec.pos and rem > 0 and rem <= 5.2 then
					R.draw_world_ring(rec.pos, 375, Color(255, 210, 96, 150), 1.8, 28, 10, scr, now)
					local r_sp, r_vis = Render.WorldToScreen(Vector(rec.pos.x, rec.pos.y, rec.pos.z + 90))
					if r_vis and not R.is_in_minimap(r_sp, scr, now) then
						local tag = rec.is_wk and "REINC" or "AEGIS"
						R.draw_world_pill(r_sp.x, r_sp.y, tag, r_col, R.coil_img, string.format("%.2fs", rem), r_col)
					end
				end
			end
		end

		-- 4C. Blink Dagger 3s Damage Cooldown Timer below Puck (when not phased; skips normal 15s cast CD tail)
		if ui.vis_blink_cd and ui.vis_blink_cd:Get() and not H.is_phased(me) then
			local b_ent = select(1, H.get_action_entity(me, "blink"))
			local b_cd = b_ent and Ability.GetCooldown(b_ent) or 0
			local b_len = (b_ent and Ability.GetCooldownLength) and (Ability.GetCooldownLength(b_ent) or 0) or 0
			if b_cd > 0.05 and b_cd <= 3.05 and (b_len <= 0 or b_len <= 3.5) then
				local b_sp, b_vis = Render.WorldToScreen(Vector(mp.x, mp.y, mp.z + 12))
				if b_vis and not R.is_in_minimap(b_sp, scr, now) then
					local b_col = Color(255, 190, 92, 240)
					R.draw_world_pill(b_sp.x, b_sp.y + 34, string.format("BLINK %.1fs", b_cd), b_col, nil, nil, nil)
				end
			end
		end
	end

	-- 5. Target Ring & Target Tracer (controlled by Additional Settings -> Target Selection switches!)
	if ui.target_indicator:Get() or ui.target_tracer:Get() then
		local vis_tgt = state.locked_target or state.preview_target
		if vis_tgt then
			local tr = state.enemies[vis_tgt]
			if tr and tr.alive and not tr.dormant and tr.pos then
				local col = ui.target_ind_color:Get() or Color(117, 240, 255, 220)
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
function H.reset_combo_transient()
	state.combo_engaged = false
	state.ww_after_jaunt_until = 0
	state.refresher_after_flank_until = 0
	state.safe_casts = 0
	state.safe_used = {}
	state.coil_combo_cast_at = 0
	state.poke_exit_phase = false
	state.sit_cache = nil
	state.last_attack_at = 0
	state.last_atk_target = nil
end

function H.reset_state()
	state.enemies = {}
	state.locked_target = nil
	state.preview_target = nil
	state.was_in_combo = false
	state.poke_no_coil = false
	state.poke_orb_thrown_at = 0
	state.poke_exit_phase = false
	state.last_game_time = nil
	state.combo_last_target = nil
	H.reset_combo_transient()
	state.eblade_flight = nil
	state.item_cast_cd = {}
	state.cached_extra_units = {}
	state.cached_extra_at = 0
	state.manual_orb_cast_at = 0
	state.manual_orb_dir = nil
	state.pending_cast = nil
	state.pending_vec_orb = nil
	state.pending_linken = nil
	state.phase_needs_stop = false
	state.last_jaunt_cast_at = 0
	state.last_self_item_at = 0
	state.last_neutral_save_at = 0
	state.last_manual_t = 0
	state.last_auto_tick = -1
	state.last_move_at = 0
	state.last_move_pos = nil
	state.last_attack_at = 0
	state.last_atk_launch_at = 0
	state.last_atk_target = nil
	state.last_unit_order_at = 0
	state.block_orders_until = 0
	state.grenade_target_cd = {}
	state.hex_flight = nil
	state.eul_flight = nil
	state.atos_flight = nil
	state.orb = nil
	state.jaunted_orb_handle = nil
	state.last_orb_cd = 0
	state.last_orb_cast_at = 0
	state.coil_cast_at = 0
	state.coil_cast_pos = nil
	state.coil_combo_cast_at = 0
	state.auto_scepter_phase_at = 0
	state.combo_orb_thrown_at = 0
	state.escape_orb_thrown_at = 0
	state.wave_clear_orb_thrown_at = 0
	state.last_orb_is_curved = false
	state.last_orb_vec_end = nil
	state.refresher_after_flank_until = 0
	state.off_target_cc_at = 0
	state.last_pre_face_at = 0
	state.last_flank_angle = nil
	state.last_flank_target = nil
	state.pos_towers = {}
	state.hazard_zones_scan = {}
	state.pos_hazards_at = 0
	state.particle_hazards = {}
	state.wheel_hazards = {}
	state.orb_particles = {}
	state.wheel_fallback_pt = nil
	state.wheel_fallback_until = 0
	state.storm_ball_units = {}
	state.sk_burrow_prev_cd = {}
	state.vs_pulse_prev = {}
	state.centaur_stomp_prev_cd = {}
	state.last_sidestep_at = 0
	state.last_wheel_turn_at = 0
	state.wheel_block_attack_until = 0
	state.last_storm_rift_at = 0
	state.reincarnations = {}
	state.escape_blinked_at = 0
	state.escape_jaunted_at = 0
	state.escape_invis_at = 0
	state.was_in_escape = false
	state.fountain_jaunt = nil
	state.fountain_cache = nil
	state.dodge_phase_until = 0
	state.dodge_release_until = 0
	state.post_phase_fast_until = 0
	state.last_dodge_tick = 0
	state.last_dodge_phase_at = 0
	state.targeted_projs = {}
	state.linear_projs = {}
	state.loc_projs = {}
	state.delayed_impacts = {}
	state.particle_dodges = {}
	state.mod_dodges = {}
	state.dynamic_cast_cache = {}
	state.last_summon_cast_scan = 0
	state.anim_threats = {}
	state.phase_casts = {}
	state.best_coil = nil
	state.best_coil_at = 0
	state.last_wand_at = 0
	state.last_coil_break_at = 0
	state.killable_cache = {}
	state.killable_cache_at = 0
	state.sit_cache = nil
	state.wave_cache_pos = nil
	state.wave_cache_towers = {}
	state.wave_cache_at = 0
	state.auto_coil_pending_until = 0
	state.auto_coil_escape_until = 0
	state.auto_coil_phase_at = 0
	state.auto_coil_phase_dur = 0
	state.in_auto_coil_exec = false
	state.dbg_cd = {}
	R.inv_badge_cache_at = -1
end

-- ============================================================================
-- GitHub Auto-Updater (ro33-it/puck-pro) & In-Game Update Card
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
		Log.Write("[Puck Pro] " .. tostring(msg))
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
	if type(load) == "function" and type(body) == "string" then
		local chunk, lerr = load(body, "puck_pro_upd", "t")
		if not chunk then
			H.upd_log("Update validate failed: Lua syntax error: " .. tostring(lerr))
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

-- One-time config migration so newly added Escape Items (Caduceus, Crella's Crozier) enable cleanly
-- without wiping user preferences and recover automatically if an older Umbrella MultiSelect save cleared flags.
function H.migrate_escape_items_once()
	if not ui.escape_items then return end
	local done = tostring(H.upd_kv_get("esc_mig_375", "") or "")
	if done == "1" then return end
	if type(ui.escape_items.ListEnabled) ~= "function" or type(ui.escape_items.Set) ~= "function" then return end
	local enabled = ui.escape_items:ListEnabled() or {}
	if #enabled == 0 then
		for _, id in ipairs(K.ESCAPE_ITEMS_ORDER or {}) do
			local d = K.ITEMS and K.ITEMS[id]
			if d and d.menu then ui.escape_items:Set(d.menu, true) end
		end
	else
		if K.ITEMS and K.ITEMS.caduceus and K.ITEMS.caduceus.menu then
			ui.escape_items:Set(K.ITEMS.caduceus.menu, true)
		end
		if K.ITEMS and K.ITEMS.crellas_crozier and K.ITEMS.crellas_crozier.menu then
			ui.escape_items:Set(K.ITEMS.crellas_crozier.menu, true)
		end
	end
	H.upd_kv_set("esc_mig_375", "1")
end

-- One-time config migration so Dream Coil is disabled by default in Auto Interrupt (user opt-in only).
function H.migrate_interrupt_coil_once()
	if not ui.interrupt_tools or type(ui.interrupt_tools.Set) ~= "function" then return end
	local done = tostring(H.upd_kv_get("mig_int_coil_382", "") or "")
	if done == "1" then return end
	if K.SPELLS and K.SPELLS.coil and K.SPELLS.coil.menu then
		ui.interrupt_tools:Set(K.SPELLS.coil.menu, false)
	end
	H.upd_kv_set("mig_int_coil_382", "1")
end

-- One-time config migration so the old 50% untouched default lowers to 25% (user custom values are preserved).
function H.migrate_exit_hp_385()
	if not ui.elusive_exit_hp or type(ui.elusive_exit_hp.Get) ~= "function" or type(ui.elusive_exit_hp.Set) ~= "function" then return end
	local done = tostring(H.upd_kv_get("mig_exit_hp_385", "") or "")
	if done == "1" then return end
	if ui.elusive_exit_hp:Get() == 50 then
		ui.elusive_exit_hp:Set(25)
	end
	H.upd_kv_set("mig_exit_hp_385", "1")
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
	if low:match("^puck_pro%s*%(%d+%)") then return true end
	if low:match("^puck_pro[_%-]%d+%.lua$") then return true end
	if low:match("^puck_pro%s*%-") then return true end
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
	local last_pos = nil
	local from = 1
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
			if sz < K.UPD_MIN_BYTES then
				f:close()
				return nil
			end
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
	if not head_txt:find("pkp_group_combo", 1, true) then return nil end
	if not head_txt:find('HERO_NAME%s*=%s*"npc_dota_hero_puck"') then return nil end
	if not head_txt:find('DB_KEY%s*=%s*"puck_pro"') then return nil end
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
	local cands = {}
	local seen = {}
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
	for i = 1, 25 do
		add_cand("puck_pro (" .. tostring(i) .. ").lua")
	end
	for i = 1, 15 do
		add_cand("puck_pro(" .. tostring(i) .. ").lua")
		add_cand("puck_pro_" .. tostring(i) .. ".lua")
		add_cand("puck_pro-" .. tostring(i) .. ".lua")
	end
	add_cand("puck_pro (1) (1).lua")
	add_cand("puck_pro (2) (1).lua")
	add_cand("puck_pro - Copy.lua")
	add_cand("puck_pro - копия.lua")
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
				if Log and type(Log.Write) == "function" then
					Log.Write("[Puck Pro] Removed duplicate script: " .. f.name .. " (" .. f.ver .. ")")
				end
			else
				locked = locked + 1
				if Log and type(Log.Write) == "function" then
					Log.Write("[Puck Pro] Failed to remove duplicate script: " .. f.name)
				end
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
		text = string.format(L("pkp_upd_st_dup"), cur, u.dup_warn)
	elseif u.checked_latest then
		text = string.format(L("pkp_upd_st_idle"), cur)
	elseif mode == 2 then
		text = string.format(L("pkp_upd_st_off"), cur)
	end
	if st == "checking" then
		text = string.format(L("pkp_upd_st_checking"), cur)
	elseif st == "downloading" then
		text = string.format(L("pkp_upd_st_downloading"), lat)
	elseif st == "avail" then
		text = string.format(L("pkp_upd_st_avail"), lat)
	elseif st == "ready" then
		text = string.format(L("pkp_upd_st_ready"), lat)
	elseif st == "err" then
		text = string.format(L("pkp_upd_st_err"), cur)
	elseif st == "nowrite" then
		text = string.format(L("pkp_upd_st_nowrite"), lat)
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
	local tag = "pkp_upd_" .. tostring(u.http_seq) .. "_" .. tostring(idx)
	local sent = HTTP.Request("GET", url, { timeout = timeout_sec or 8, headers = { ["User-Agent"] = "Umbrella-PuckPro" } }, function(res)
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
	local sections = {}
	local cur_sec = nil
	local cur_lang = nil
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
	if not api_url or api_url == "" then
		on_done("main")
		return
	end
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
			for _, m in ipairs(K.UPD_MIRRORS) do
				urls[#urls + 1] = H.upd_mirror_url(m, ref, "changelog.txt")
			end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do
			urls[#urls + 1] = H.upd_mirror_url(m, "main", "changelog.txt")
		end
		if target_ver and target_ver ~= "" and target_ver ~= "main" and target_ver ~= ref then
			for _, m in ipairs(K.UPD_MIRRORS) do
				urls[#urls + 1] = H.upd_mirror_url(m, target_ver, "changelog.txt")
			end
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
	if pref_ref then
		do_fetch(pref_ref)
	else
		H.upd_resolve_head_ref(do_fetch)
	end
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
	local lines = {}
	local cur = ""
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
		return { L("pkp_upd_card_fallback") }
	end
	local local_list = is_ru and K.CHANGELOG.ru or K.CHANGELOG.en
	if local_list and #local_list > 0 then return local_list end
	return K.CHANGELOG.en or { L("pkp_upd_card_fallback") }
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
			if list and #list > 0 then
				out[#out + 1] = { ver = e.ver, items = list }
			end
		end
		if #out > 0 then return out end
	end
	return { { ver = K.VERSION, items = H.upd_notes_for_card() } }
end

function H.upd_get_layout(text_w)
	local u = state.upd
	local lang = localization.GetLanguage()
	local c = u.layout_cache
	if c
		and c.mode == u.card_mode
		and c.latest == u.latest
		and c.notes == u.remote_notes
		and c.history == u.remote_history
		and c.lang == lang
		and c.text_w == text_w
		and c.font_n == R.font_n
		and c.font_b == R.font_b
	then
		return c
	end
	local sections = H.upd_sections_for_card()
	local multi_ver = (#sections > 1)
	local wrapped_secs = {}
	local y = 0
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
		mode = u.card_mode,
		latest = u.latest,
		notes = u.remote_notes,
		history = u.remote_history,
		lang = lang,
		text_w = text_w,
		font_n = R.font_n,
		font_b = R.font_b,
		multi_ver = multi_ver,
		content_h = y,
		sections = wrapped_secs,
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
		if not u.card_open then
			H.upd_open_card("downloading")
		else
			u.card_mode = "downloading"
		end
	end
	H.upd_refresh_ui()
	local is_stale = function() return u.req_id ~= my_id end
	local function start_download(ref)
		if is_stale() then return end
		local urls = {}
		if ref and ref ~= "" and ref ~= "main" then
			for _, m in ipairs(K.UPD_MIRRORS) do
				urls[#urls + 1] = H.upd_mirror_url(m, ref, K.UPD_FILE)
			end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do
			urls[#urls + 1] = H.upd_mirror_url(m, "main", K.UPD_FILE)
		end
		if target_ver and target_ver ~= "" and target_ver ~= "main" and target_ver ~= ref then
			for _, m in ipairs(K.UPD_MIRRORS) do
				urls[#urls + 1] = H.upd_mirror_url(m, target_ver, K.UPD_FILE)
			end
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
				Render.CenteredNotification(string.format(L("pkp_upd_toast_ready"), target_ver), 5.0)
			end
		end, is_stale)
	end
	if u.head_sha and #u.head_sha == 40 then
		start_download(u.head_sha)
	else
		H.upd_resolve_head_ref(start_download, is_stale)
	end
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
			for _, m in ipairs(K.UPD_MIRRORS) do
				urls[#urls + 1] = H.upd_mirror_url(m, ref, "version.txt")
			end
		end
		for _, m in ipairs(K.UPD_MIRRORS) do
			urls[#urls + 1] = H.upd_mirror_url(m, "main", "version.txt")
		end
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
					Render.CenteredNotification(string.format(L("pkp_upd_toast_latest"), K.VERSION), 4.0)
				end
				return
			end
			u.latest = rv
			local cur_mode = ui.upd_mode and ui.upd_mode:Get() or 0
			if cur_mode == 1 then
				H.upd_install(rv, manual)
				return
			end
			u.st = "avail"
			H.upd_refresh_ui()
			if manual then
				u.auto_shown = rv
				H.upd_open_card("avail")
			end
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
						Render.CenteredNotification(string.format(L("pkp_upd_toast_avail"), rv), 6.0)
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
		Render.CenteredNotification(string.format(L("pkp_upd_toast_dedup_lock"), locked), 9.0)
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
				Render.CenteredNotification(string.format(L("pkp_upd_toast_dedup"), removed), 7.0)
			end
		elseif Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("pkp_upd_toast_dedup"), removed), 7.0)
		end
	end
	local prev_cleaned = tonumber(H.upd_kv_get("dup_cleaned", "")) or 0
	if prev_cleaned > 0 and not u.dup_reload_at then
		H.upd_kv_set("dup_cleaned", nil)
		if Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("pkp_upd_toast_dedup"), prev_cleaned), 7.0)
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
	if u.last_lang ~= lang or u.last_mode ~= cur_mode_ui then
		H.upd_refresh_ui()
	end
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
		if Engine and type(Engine.ReloadScriptSystem) == "function" then
			Engine.ReloadScriptSystem()
		end
		return
	end
	if u.pending_reload and u.reload_at and clk >= u.reload_at then
		if (not in_game) or u.force_reload then
			u.reload_at = nil
			if Engine and type(Engine.ReloadScriptSystem) == "function" then
				Engine.ReloadScriptSystem()
			end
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
			u.card_rect = nil
			u.btns = {}
			u.sb_rect = nil
			u.sb_drag = nil
		end
		return
	end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if in_game and u.card_mode == "done" then
		u.card_open = false
		u.card_rect = nil
		u.btns = {}
		u.sb_rect = nil
		u.sb_drag = nil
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
	local header_h = 46
	local footer_h = 30
	local h = pad + header_h + 10 + view_h + extra_h + 10 + footer_h + pad

	local px = math.max(12, math.floor(scr.x - w - 20))
	local py = math.floor(64 + (1 - e) * 8)
	u.card_rect = { x = px, y = py, w = w, h = h }
	u.btns = {}

	-- Shadow + Card background + Outline + Top accent line
	Render.FilledRect(Vec2(px - 2, py + 3), Vec2(px + w + 2, py + h + 5), Color(0, 0, 0, math.floor(105 * e)), 12, Enum.DrawFlags.RoundCornersAll)
	Render.FilledRect(Vec2(px, py), Vec2(px + w, py + h), upd_col_alpha(theme.bg, e * 0.96), 10, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(px, py), Vec2(px + w, py + h), upd_col_alpha(theme.outline, e), 10, Enum.DrawFlags.RoundCornersAll, 1.0)
	Render.FilledRect(Vec2(px + 12, py), Vec2(px + w - 12, py + 2), upd_col_alpha(ac, 0.88 * e), 1, Enum.DrawFlags.RoundCornersAll)

	local ix = px + pad
	local iy = py + pad + 2
	if R.hero_img then
		Render.Image(R.hero_img, Vec2(ix, iy), Vec2(24, 24), Color(255, 255, 255, math.floor(255 * e)), 5, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
	end

	local tx = ix + 34
	Render.Text(R.font_panel, 15, L("pkp_upd_card_title"), Vec2(tx, py + pad - 1), upd_col_alpha(theme.text, e))
	local sub_key = "pkp_upd_card_sub_cur"
	if u.card_mode == "done" or is_ready then
		sub_key = "pkp_upd_card_sub_done"
	elseif is_avail then
		sub_key = "pkp_upd_card_sub_avail"
	end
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
	local pw = psz.x + 14
	local ph = 20
	local cx = px + w - pad - 20
	local cy = py + pad + 1
	local pbx = cx - pw - 8
	local pby = cy + 1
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
		u.sb_rect = {
			x = trk_x - 8,
			y = trk_y0 - 4,
			w = 20,
			h = trk_h + 8,
			trk_x = trk_x,
			trk_y0 = trk_y0,
			trk_h = trk_h,
			th_y = th_y,
			th_h = th_h,
			travel = travel,
		}
	else
		u.sb_rect = nil
		u.sb_drag = nil
	end

	local scroll_px = math.floor(u.scroll or 0)
	local base_y = body_top - scroll_px
	local vis_top = scroll_px - 24
	local vis_bot = scroll_px + view_h + 24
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
					local lines = b.lines
					for j = 1, #lines do
						local ly = by + (j - 1) * 17
						if ly + 17 >= body_top and ly <= body_bot then
							Render.Text(R.font_n, 13, lines[j], Vec2(px + pad + 14, ly), col_txt)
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
		Render.Text(R.font_n, 12, L("pkp_upd_card_dl"), Vec2(px + pad, y), Color(180, 186, 198, math.floor(240 * e)))
		local bar_y = y + 17
		local bar_w = w - pad * 2
		Render.FilledRect(Vec2(px + pad, bar_y), Vec2(px + pad + bar_w, bar_y + 4), Color(255, 255, 255, math.floor(20 * e)), 2, Enum.DrawFlags.RoundCornersAll)
		local seg_w = math.floor(bar_w * 0.35)
		local travel = bar_w - seg_w
		local phase = (clk * 1.4) % 1
		local sx = px + pad + math.floor(travel * phase)
		Render.FilledRect(Vec2(sx, bar_y), Vec2(sx + seg_w, bar_y + 4), Color(ac.r, ac.g, ac.b, math.floor(235 * e)), 2, Enum.DrawFlags.RoundCornersAll)
	elseif is_ready then
		Render.Text(R.font_n, 12, L("pkp_upd_card_ready"), Vec2(px + pad, y + 4), Color(94, 224, 140, math.floor(245 * e)))
	end

	local fy = py + h - pad - footer_h
	local inner_w = w - pad * 2
	if is_ready then
		local bw1 = math.floor((inner_w - 8) * 0.6)
		local bw2 = inner_w - 8 - bw1
		H.upd_draw_btn("reload", px + pad, fy, bw1, footer_h, L("pkp_upd_btn_reload"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + 8, fy, bw2, footer_h, L("pkp_upd_btn_later"), "soft", e, ac)
	elseif is_avail then
		local gap = 6
		local bw3 = math.floor((inner_w - gap * 2) * 0.30)
		local bw2 = math.floor((inner_w - gap * 2) * 0.28)
		local bw1 = inner_w - gap * 2 - bw2 - bw3
		H.upd_draw_btn("update", px + pad, fy, bw1, footer_h, L("pkp_upd_btn_update"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + gap, fy, bw2, footer_h, L("pkp_upd_btn_later"), "soft", e, ac)
		H.upd_draw_btn("skip", px + pad + bw1 + gap + bw2 + gap, fy, bw3, footer_h, L("pkp_upd_btn_skip"), "ghost", e, ac)
	else
		H.upd_draw_btn("ok", px + pad, fy, inner_w, footer_h, L("pkp_upd_btn_ok"), "soft", e, ac)
	end
end

function H.upd_on_key(data)
	local u = state.upd
	if not u.card_open or not data then return true end
	if data.key == Enum.ButtonCode.KEY_ESCAPE and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		u.card_open = false
		u.sb_drag = nil
		return false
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
			local step = is_scroll_up and -42 or 42
			u.scroll = H.clamp((u.scroll or 0) + step, 0, u.max_scroll)
		end
		return false
	end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN and (u.max_scroll or 0) > 0 and (inside or not Heroes.GetLocal()) then
		if data.key == Enum.ButtonCode.KEY_UP or data.key == Enum.ButtonCode.KEY_DOWN
			or data.key == Enum.ButtonCode.KEY_PAGEUP or data.key == Enum.ButtonCode.KEY_PAGEDOWN
		then
			local kstep = (data.key == Enum.ButtonCode.KEY_UP) and -34
				or (data.key == Enum.ButtonCode.KEY_DOWN) and 34
				or (data.key == Enum.ButtonCode.KEY_PAGEUP) and -140
				or 140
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
		if inside then
			u.mouse_down = true
			return false
		end
		return true
	elseif data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if u.sb_drag then
			u.sb_drag = nil
			u.mouse_down = false
			return false
		end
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
						if Engine and type(Engine.ReloadScriptSystem) == "function" then
							Engine.ReloadScriptSystem()
						end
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
	ui.upd_check:SetCallback(function()
		H.upd_check(true)
	end)
end
if ui.upd_changelog then
	ui.upd_changelog:SetCallback(function()
		local u = state.upd
		if u.card_open then
			u.card_open = false
			return
		end
		local mode = u.pending_reload and "ready" or ((u.st == "avail") and "avail" or "whatsnew")
		H.upd_open_card(mode)
		if mode == "avail" or mode == "ready" then
			H.upd_fetch_changelog(u.latest, function(notes)
				if notes then
					u.remote_notes = notes
					u.layout_cache = nil
				end
			end)
		else
			H.upd_fetch_remote_history()
		end
	end)
end
if ui.upd_reload then
	ui.upd_reload:SetCallback(function()
		if Engine and type(Engine.ReloadScriptSystem) == "function" then
			Engine.ReloadScriptSystem()
		end
	end)
end

-- ============================================================================
-- Umbrella API v2.0 Callbacks
-- ============================================================================
local script = {}

function script.OnScriptsLoaded()
	H.upd_dedup_on_load()
	H.upd_refresh_ui()
	H.dbg("Loaded Puck Pro " .. K.VERSION)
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
	local in_game = Engine.IsInGame()
	local me = in_game and Heroes.GetLocal() or nil
	local hero_ok = (not in_game) or (not me) or H.is_puck(me)
	if state.last_binds_hero_ok ~= hero_ok then
		state.last_binds_hero_ok = hero_ok
		if ui.refresh_disabled then
			ui.refresh_disabled()
		end
	end
	if not ui.enable:Get() then return end
	if not in_game then return end
	if not me or not H.is_puck(me) then return end

	-- Death cleanup (clears stale pending casts, Linken waits, locked target, Orb & phase timers)
	if not Entity.IsAlive(me) then
		state.pending_cast = nil
		state.pending_vec_orb = nil
		state.pending_linken = nil
		state.locked_target = nil
		state.preview_target = nil
		state.orb = nil
		state.eblade_flight = nil
		state.dodge_phase_until = 0
		state.dodge_release_until = 0
		state.last_dodge_phase_at = 0
		state.loc_projs = {}
		state.delayed_impacts = {}
		state.particle_dodges = {}
		state.mod_dodges = {}
		state.phase_casts = {}
		state.anim_threats = {}
		state.wheel_hazards = {}
		state.orb_particles = {}
		state.wheel_fallback_pt = nil
		state.wheel_fallback_until = 0
		state.storm_ball_units = {}
		state.sk_burrow_prev_cd = {}
		state.vs_pulse_prev = {}
		state.centaur_stomp_prev_cd = {}
		state.wheel_block_attack_until = 0
		state.fountain_jaunt = nil
		state.was_in_combo = false
		state.was_in_escape = false
		state.poke_no_coil = false
		H.reset_combo_transient()
		return
	end

	-- Pause guard
	if GameRules and type(GameRules.IsPaused) == "function" and GameRules.IsPaused() then
		return
	end

	-- Backward time-jump reset (Demo Hero reset / replay rewind)
	local now = H.now()
	if state.last_game_time and (now + 5.0) < state.last_game_time then
		H.reset_state()
	end
	state.last_game_time = now

	H.update_enemies(me, now)
	H.update_orb_tracker(me, now)
	H.tick_pending_vec_orb(me, now)

	local input_blocked = Input.IsInputCaptured()
	local combo_down = (not input_blocked) and ui.combo_key:IsDown()
	local escape_down = (not input_blocked) and ui.escape_key:IsDown()
	local coil_down = (not input_blocked) and ui.coil_key:IsDown()
	local poke_down = (not input_blocked) and ui.poke_key:IsDown()
	local fj_down = (not input_blocked) and ui.fountain_jaunt_key:IsDown()
	local wave_down = (not input_blocked) and ui.wave_clear_key:IsDown()
	local any_combo_down = combo_down or coil_down or poke_down
	local active_key = any_combo_down or escape_down or wave_down
	local prev_poke_nc = state.poke_no_coil == true
	state.poke_no_coil = poke_down and (not combo_down) and (not coil_down)
	if state.poke_no_coil ~= prev_poke_nc then
		state.combo_engaged = false
		state.safe_casts = 0
		state.safe_used = {}
	end

	-- Combo / Dream Coil Combo press & release edge cleanup
	if any_combo_down and not state.was_in_combo then
		state.pending_cast = nil
		state.pending_linken = nil
		state.fountain_jaunt = nil
		H.reset_combo_transient()
		state.was_in_combo = true
	elseif (not any_combo_down) and state.was_in_combo then
		state.was_in_combo = false
		if not escape_down then
			state.pending_cast = nil
		end
		state.pending_linken = nil
		H.reset_combo_transient()
		state.locked_target = nil
	end
	if escape_down and not state.was_in_escape then
		state.fountain_jaunt = nil
		state.pending_linken = nil
		state.escape_blinked_at = 0
		state.escape_jaunted_at = 0
		-- Cancel stale offensive pending cast immediately so Escape responds on Frame 0!
		if state.pending_cast then
			local pid = state.pending_cast.id
			if pid ~= "orb" and pid ~= "jaunt" and pid ~= "phase" and pid ~= "blink" and pid ~= "wind_waker" and pid ~= "eul" and pid ~= "fallen_sky" then
				state.pending_cast = nil
			end
		end
		state.was_in_escape = true
	elseif (not escape_down) and state.was_in_escape then
		state.was_in_escape = false
	end
	if escape_down then
		state.fountain_jaunt = nil
	end

	local coil_use_cursor = coil_down and (ui.coil_cursor_lock and ui.coil_cursor_lock:Get())
	H.compute_best_coil(me, coil_down or ui.auto_coil_blink:Get(), now, coil_down, coil_use_cursor)

	-- Emergency Auto Phase Shift Dodger + Wheel Turn-Away + Anti-Storm Rift run before combos (except during Escape / Fountain-Jaunt / Poke forced Jaunt exit / stealth!)
	local fj_busy = state.fountain_jaunt ~= nil and (state.fountain_jaunt.stage == "channeling" or state.fountain_jaunt.stage == "refill")
	local dodge_allow_phase = (not any_combo_down) or ui.combo_abilities:Get(K.SPELLS.phase.menu)
	local poke_force_exit = state.poke_no_coil and state.orb and (
		H.orb_remaining_time(now) <= (0.35 + H.ping())
		or (state.poke_exit_phase and H.is_phased(me) and (state.dodge_phase_until or 0) <= now)
	)
	if (not escape_down) and (not fj_busy) and (not poke_force_exit) and (not H.is_stealth_protected(me, now)) then
		if H.run_auto_dodge(me, active_key or (state.fountain_jaunt ~= nil), now, dodge_allow_phase) then
			return
		end
		local mp_w = Entity.GetAbsOrigin(me)
		if mp_w and H.avoid_wheel_of_wonder(me, mp_w, now) then
			return
		end
		if H.run_anti_storm_rift(me, now) then
			return
		end
	end

	if escape_down then
		H.run_auto_wand_faerie(me, now, true)
		H.run_escape(me, now)
		return
	end

	if wave_down then
		H.run_wave_clear(me, now)
		return
	end

	-- One-press Fountain-Jaunt (TP + Orb Refill -> Auto Bottle -> 0.15s Jaunt Snap Back!)
	if fj_down and not state.fountain_jaunt then
		H.start_fountain_jaunt(me, now)
	end
	if state.fountain_jaunt then
		if H.run_fountain_jaunt(me, now) then
			return
		end
	end

	H.run_auto_wand_faerie(me, now, false)

	if coil_down then
		-- Step 1: Execute optimal Blink + Dream Coil + Waning Rift (anchored to cursor hero when coil_cursor_lock is enabled!)
		if H.execute_best_coil(me, 1, true, true, now, coil_use_cursor) then
			return
		end
		-- Step 2: Seamlessly continue into the unified Pro Combo!
		if (now - (state.coil_combo_cast_at or 0)) <= 6.0 and (state.safe_casts or 0) == 0 then
			state.safe_casts = 1
		end
		local target = H.select_coil_followup_target(me, now)
		if target then
			H.run_combo(me, target, now)
		elseif (not H.is_phased(me)) and now - state.last_move_at >= 0.14 and H.queue_len() < 2 and not state.pending_cast then
			local cp = Input.GetWorldCursorPos()
			if cp then
				NPC.MoveTo(me, cp, false, false, false, false, K.ORDER_ID, false)
				state.last_move_at = now
			end
		end
		return
	end

	if combo_down or poke_down then
		local target = H.select_target(me, true, now)
		H.run_combo(me, target, now)
		return
	end

	-- Idle: clear locked_target (keep separate preview_target for indicator) & run passive automations
	state.locked_target = nil
	H.select_target(me, false, now)

	-- Never break Silver Edge / Shadow Blade / Glimmer escape invisibility with passive automations!
	if H.is_stealth_protected(me, now) then return end

	if H.run_orb_helper(me, now) then return end
	if H.try_self_items(me, now, false, false) then return end
	if H.try_neutral_saves(me, false, now, false) then return end
	if H.run_auto_coil(me, now) then return end
	if H.run_auto_coil_break(me, now) then return end
	if H.run_auto_coil_escape(me, now) then return end
	if H.run_auto_scepter_windwaker(me, now) then return end
	if H.run_auto_interrupt(me, now) then return end
	if H.run_auto_ks(me, now) then return end
end

function script.OnDraw()
	if not ui.enable:Get() then return end
	R.ensure_fonts()
	local scr = Render.ScreenSize()
	local now = H.now()
	local me = H.get_me()
	if (not me) or H.is_puck(me) then
		R.draw_builtin_warning(scr, now)
	end
	if not me or not H.is_puck(me) then return end

	R.draw_world_visuals(me, scr, now)
	R.draw_inventory_badges(me, scr, now)
end

function script.OnKeyEvent(data)
	if H.upd_on_key(data) == false then return false end
	if not ui.enable:Get() then return true end
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end

	local mx, my = Input.GetCursorPos()

	-- Clickable Inventory On/Off Badges (exact invoker_pro.lua behavior)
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
	if now < state.block_orders_until then return false end

	local ord = data.order
	if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_VECTOR_TARGET_POSITION
		and data.ability and Entity.IsAbility(data.ability) and data.position
		and Ability.GetName(data.ability) == K.SPELLS.orb.ability then
		state.manual_orb_vec_at = now
		state.last_orb_vec_end = H.copy_vec(data.position)
		state.last_orb_is_curved = true
	end
	if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
		or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET
		or ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET then
		state.last_manual_t = now

		if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET
			and data.ability and Entity.IsAbility(data.ability)
			and Ability.GetName(data.ability) == K.SPELLS.jaunt.ability then
			state.last_jaunt_cast_at = now
		end

		if ord == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
			and data.ability and Entity.IsAbility(data.ability) and data.position then
			local aname = Ability.GetName(data.ability)
			if aname == K.SPELLS.orb.ability then
				state.manual_orb_cast_at = now
				if (now - (state.manual_orb_vec_at or 0)) > 0.35 then
					state.last_orb_is_curved = false
					state.last_orb_vec_end = nil
				end
				local mp = Entity.GetAbsOrigin(me)
				if mp then
					local dx, dy, len = H.norm2d(data.position.x - mp.x, data.position.y - mp.y)
					if len > 1 then
						state.manual_orb_dir = Vector(dx, dy, 0)
					end
				end
			elseif aname == K.SPELLS.coil.ability then
				if not data.queue and (Ability.GetCooldown(data.ability) or 0) <= 0.05 then
					state.coil_cast_pos = H.copy_vec(data.position)
					state.coil_cast_at = now
				end
			elseif ui.orb_max_range:Get() and not data.queue then
				for i = 1, #K.ITEMS.blink.names do
					if aname == K.ITEMS.blink.names[i] then
						local mp = Entity.GetAbsOrigin(me)
						local max_r = H.spell_cast_range(me, data.ability, K.ITEMS.blink, "blink")
						if mp and (Ability.GetCooldown(data.ability) or 0) <= 0.05
							and not H.is_rooted_or_leashed(me)
							and H.dist2d(mp, data.position) > max_r then
							Ability.CastPosition(data.ability, H.extend2d(mp, data.position, max_r - 20), false, false, true, K.ORDER_ID, false)
							return false
						end
						break
					end
				end
			end
		end
	end
	return true
end

function script.OnProjectile(data)
	if not ui.enable:Get() or not data then return end
	local me = H.get_me()
	if not me then return end
	-- Track Puck's own attack projectile launches (ignore Scepter Coil shots on other units while swinging manually!)
	if data.isAttack and H.same_entity(data.source, me) then
		if (not state.last_atk_target) or H.same_entity(data.target, state.last_atk_target) or (not NPC.IsAttacking(me)) then
			state.last_atk_launch_at = H.now()
		end
		return
	end
	if not H.same_entity(data.target, me) then return end
	if data.source and Entity.IsSameTeam(me, data.source) then return end

	local ab_name = (data.ability and Entity.IsEntity(data.ability) and Ability.GetName and Ability.GetName(data.ability)) or ""
	local pname = tostring(data.fullName or data.name or ""):lower()
	local is_pa_src = (data.source and Entity.IsEntity(data.source) and (NPC.GetUnitName and NPC.GetUnitName(data.source) == "npc_dota_hero_phantom_assassin")) == true
	if ab_name == "phantom_assassin_stifling_dagger"
		or (pname:find("stifling_dagger", 1, true) ~= nil)
		or ((not data.isAttack) and is_pa_src) then
		return
	end
	local is_sniper_src = (data.source and Entity.IsEntity(data.source) and (NPC.GetUnitName and NPC.GetUnitName(data.source) == "npc_dota_hero_sniper")) == true
	local is_assassinate = (ab_name == "sniper_assassinate")
		or (pname:find("assassinate", 1, true) ~= nil)
		or ((not data.isAttack) and is_sniper_src and ab_name ~= "sniper_concussive_grenade" and ab_name ~= "sniper_shrapnel")
	if is_assassinate and ((not data.moveSpeed) or data.moveSpeed <= 0) then
		return
	end

	local mp = Entity.GetAbsOrigin(me)
	if not mp then return end
	local now = H.now()
	local speed = (data.moveSpeed and data.moveSpeed > 0) and data.moveSpeed or 1000
	local src_pos = (data.position and (math.abs(data.position.x) > 1 or math.abs(data.position.y) > 1)) and data.position or nil
	local src_dormant = data.source and Entity.IsEntity(data.source) and Entity.IsDormant(data.source)
	if (not src_pos) and data.source and Entity.IsEntity(data.source) and (not src_dormant) then
		src_pos = Entity.GetAbsOrigin(data.source)
	end
	if (not src_pos) and data.source and state.enemies[data.source] then
		local tr = state.enemies[data.source]
		if tr.pos and (now - (tr.last_seen or 0)) <= 2.5 then
			src_pos = H.copy_vec(tr.pos)
		end
	end

	local fog_unknown = false
	local impact_t, max_impact_t, server_max_t
	if src_pos then
		local dist = H.dist2d(src_pos, mp)
		impact_t = now + (dist / speed)
		if (not is_assassinate) and data.maxImpactTime and data.maxImpactTime > now and (data.maxImpactTime - now) < 6.0 then
			server_max_t = data.maxImpactTime
			impact_t = math.min(impact_t, data.maxImpactTime)
		end
	elseif data.maxImpactTime and data.maxImpactTime > now and (data.maxImpactTime - now) < 6.0 then
		server_max_t = data.maxImpactTime
		impact_t = data.maxImpactTime
	else
		fog_unknown = true
		local min_d = is_assassinate and 1150 or 600
		local max_d = is_assassinate and 3150 or 1400
		impact_t = now + (min_d / speed)
		max_impact_t = now + (max_d / speed)
	end

	local hkey = data.handle or ("p_" .. tostring(now) .. "_" .. tostring(speed))
	state.targeted_projs[hkey] = {
		source = data.source,
		name = (ab_name ~= "" and ab_name) or (data.name or ""),
		speed = speed,
		is_attack = data.isAttack == true,
		is_assassinate = is_assassinate,
		fog_unknown = fog_unknown,
		max_impact_t = max_impact_t,
		server_max_t = server_max_t,
		dodgeable = data.dodgeable ~= false,
		created_t = now,
		cur_pos = src_pos,
		impact_t = impact_t,
	}
	if is_assassinate then
		H.dbg_throttled("dodge_sniper_ult", 0.4,
			string.format("Dodger Sniper Assassinate: spd=%d eta=%.2fs fog=%s", math.floor(speed), impact_t - now, tostring(fog_unknown)))
	end
end

function script.OnTargetProjectileDestroy(data)
	if data and data.handle then
		state.targeted_projs[data.handle] = nil
	end
end

function script.OnLinearProjectileCreate(data)
	if not ui.enable:Get() or not data then return end
	local me = H.get_me()
	if not me then return end

	local now = H.now()
	local fname = (data.fullName or data.name or ""):lower()
	local speed = (data.maxSpeed and data.maxSpeed > 0) and data.maxSpeed
		or (data.velocity and data.velocity:Length2D()) or 750
	if speed < 10 then speed = 750 end
	local dist = (data.distance and data.distance > 0) and data.distance or 1950

	local mp = Entity.GetAbsOrigin(me)
	local near_me = data.origin and mp and (H.dist2d(data.origin, mp) <= 280)
	local recent_orb_cast = (state.pending_cast and state.pending_cast.id == "orb")
		or ((now - (state.last_orb_cast_at or 0)) <= 0.45)
		or ((now - (state.combo_orb_thrown_at or 0)) <= 0.80)
		or ((now - (state.escape_orb_thrown_at or 0)) <= 0.80)
		or ((now - (state.wave_clear_orb_thrown_at or 0)) <= 0.80)
	local looks_like_orb = fname:find("illusory_orb", 1, true) ~= nil
		or fname:find("puck_orb", 1, true) ~= nil
		or (H.same_entity(data.source, me) and (fname:find("puck", 1, true) ~= nil or (speed >= 450 and speed <= 1250)))
		or ((not data.source) and near_me and speed >= 500 and speed <= 1200 and ((not state.orb) and recent_orb_cast))

	if looks_like_orb and (H.same_entity(data.source, me) or ((not data.source) and near_me)) then
		local prev = state.orb
		local is_fj = (state.fountain_jaunt ~= nil) or (prev and prev.is_fountain_jaunt == true)
		local is_wave_o = ((now - (state.wave_clear_orb_thrown_at or 0)) <= 0.85) or (prev and prev.is_wave_clear == true)
		local is_combo_orb = (not is_fj) and (not is_wave_o)
			and (((now - (state.combo_orb_thrown_at or 0)) <= 0.85) or (prev and prev.is_combo == true))
		local is_esc = (not is_fj) and (not is_wave_o) and (not is_combo_orb)
			and (((now - (state.escape_orb_thrown_at or 0)) <= 0.65) or (prev and prev.is_escape == true))
		local orb_ab = H.get_action_entity(me, "orb")
		local is_vec_o = orb_ab ~= nil and H.has_behavior(orb_ab, Enum.AbilityBehavior.DOTA_ABILITY_BEHAVIOR_VECTOR_TARGETING)
		local is_curved = (prev and prev.is_curveball == true)
			or (state.fountain_jaunt ~= nil and state.fountain_jaunt.orb_is_curved == true)
			or (is_vec_o and (state.last_orb_is_curved == true) and ((now - math.max(state.last_orb_cast_at or 0, state.manual_orb_vec_at or 0)) <= 0.85))
		local raw_life = dist / speed
		if is_curved then
			raw_life = math.max(raw_life, is_fj and 4.95 or (is_combo_orb and 3.60 or 4.20))
		end
		local is_script_orb = (now - (state.last_orb_cast_at or 0)) <= 0.65
		local is_manual_orb = (prev and prev.is_manual == true)
			or ((now - (state.manual_orb_cast_at or 0)) <= 0.85)
			or ((not is_script_orb) and (not is_esc) and (not is_fj) and (not is_combo_orb) and (not is_wave_o))
		local keep_prev = prev ~= nil and (now - (prev.cast_time or 0)) <= 0.45
			and ((not data.origin) or (not prev.origin) or H.dist2d(prev.origin, data.origin) <= 320)
		state.orb = {
			handle = data.handle,
			origin = (keep_prev and prev.origin) or data.origin,
			pos = (keep_prev and prev.prt_live and prev.pos) or data.origin,
			pos_at = (keep_prev and prev.prt_live and prev.pos_at) or now,
			velocity = (keep_prev and prev.prt_live and prev.velocity) or data.velocity,
			init_velocity = (prev and prev.init_velocity) or (data.velocity and H.copy_vec(data.velocity) or nil),
			trail = (keep_prev and prev.trail and #prev.trail > 1) and prev.trail or (data.origin and { H.copy_vec(data.origin) } or nil),
			prt_index = keep_prev and prev.prt_index or nil,
			prt_live = keep_prev and prev.prt_live or false,
			curve_end = (prev and prev.curve_end) or (is_curved and state.last_orb_vec_end and H.copy_vec(state.last_orb_vec_end)) or nil,
			is_curveball = is_curved,
			max_dist = dist,
			speed = speed,
			cast_time = (keep_prev and prev.cast_time) or now,
			max_life = raw_life,
			is_escape = is_esc,
			is_wave_clear = is_wave_o,
			is_combo = is_combo_orb,
			is_fountain_jaunt = is_fj,
			is_manual = is_manual_orb,
		}
		return
	end

	if data.source and Entity.IsSameTeam(me, data.source) then return end
	if not data.origin or not data.velocity then return end
	local vlen = data.velocity:Length2D()
	if vlen < 10 then return end

	if fname:find("assassinate", 1, true) or fname:find("crosshair", 1, true)
		or fname:find("static_remnant", 1, true) or fname:find("stormspirit_remnant", 1, true) then
		return
	end
	if fname:find("mirana_arrow", 1, true)
		or fname:find("mirana_spell_arrow", 1, true)
		or fname:find("spell_arrow", 1, true)
		or (data.source and Entity.IsEntity(data.source) and NPC.GetUnitName and NPC.GetUnitName(data.source) == "npc_dota_hero_mirana") then
		return
	end
	if fname:find("ringmaster_wheel_projectile", 1, true) and not fname:find("dagger", 1, true) then
		if ui.dodge_turn_wheel and ui.dodge_turn_wheel:Get() then
			local end_p = Vector(
				data.origin.x + (data.velocity.x / vlen) * dist,
				data.origin.y + (data.velocity.y / vlen) * dist,
				data.origin.z or 0
			)
			local flight_t = dist / vlen
			local wkey = "lin_" .. tostring(data.handle or (tostring(now) .. "_" .. tostring(math.floor(end_p.x))))
			state.wheel_hazards[wkey] = {
				pos = H.copy_vec(end_p),
				r = 600,
				active_at = now + flight_t - 0.12,
				expire_at = now + flight_t + 4.3,
				locked = true,
			}
		end
		return
	end

	local lkey = data.handle or ("l_" .. tostring(now) .. "_" .. tostring(vlen))
	local lrad = H.linear_proj_radius(fname ~= "" and fname or (data.name or ""), data)
	if fname:find("burrowstrike", 1, true) and data.source and Entity.IsEntity(data.source) then
		state.linear_projs["sk_burrow_" .. tostring(Entity.GetIndex(data.source))] = nil
	end
	if fname:find("aether_remnant", 1, true) then
		local dir = Vector(data.velocity.x / vlen, data.velocity.y / vlen, 0)
		local land_p = Vector(data.origin.x + dir.x * dist, data.origin.y + dir.y * dist, data.origin.z or 0)
		local flight_t = dist / vlen
		state.particle_hazards["rem_" .. tostring(data.handle or math.floor(land_p.x))] = {
			pos = H.copy_vec(land_p),
			r = 260,
			expire_at = now + flight_t + 5.0,
		}
		if mp and H.dist2d(mp, land_p) <= 230 then
			state.delayed_impacts["vs_rem_" .. tostring(data.handle or math.floor(land_p.x))] = {
				pos = H.copy_vec(land_p),
				r = 185,
				hit_time = now + flight_t + 0.36,
				ab_name = "void_spirit_aether_remnant",
				caster = data.source,
				created_t = now,
			}
		end
	end
	state.linear_projs[lkey] = {
		source = data.source,
		name = fname ~= "" and fname or (data.name or ""),
		origin = data.origin,
		velocity = data.velocity,
		dir = Vector(data.velocity.x / vlen, data.velocity.y / vlen, 0),
		dist = dist,
		speed = vlen,
		radius = lrad,
		created_t = now,
		max_life = dist / vlen,
	}
	H.dbg_throttled("dodge_lin_" .. tostring(fname ~= "" and fname or "anon"), 0.5,
		"Dodger linear proj: " .. tostring(fname ~= "" and fname or data.name) .. " spd=" .. tostring(math.floor(vlen)) .. " r=" .. tostring(math.floor(lrad)))
end

function script.OnProjectileLoc(data)
	if not ui.enable:Get() or not ui.auto_dodge:Get() or not data then return end
	local me = H.get_me()
	if not me then return end
	if data.source and Entity.IsEntity(data.source) and Entity.IsSameTeam(me, data.source) then return end

	local target_pos = data.targetLoc or data.target_loc or data.endPosition or data.position
	if not target_pos then return end
	local origin = data.origin or data.startPosition or (data.source and Entity.IsEntity(data.source) and Entity.GetAbsOrigin(data.source)) or nil
	local now = H.now()
	local speed = (data.moveSpeed and data.moveSpeed > 0) and data.moveSpeed
		or (data.speed and data.speed > 0 and data.speed)
		or 0

	local impact_t = nil
	if data.expireTime and data.expireTime > now and data.expireTime <= (now + 4.0) then
		impact_t = data.expireTime
	elseif data.maxImpactTime and data.maxImpactTime > now and data.maxImpactTime <= (now + 4.0) then
		impact_t = data.maxImpactTime
	elseif speed > 50 and origin then
		impact_t = now + (H.dist2d(origin, target_pos) / speed)
	else
		impact_t = now + 0.72
	end

	local fname = tostring(data.fullName or data.name or ""):lower()
	if fname:find("assassinate", 1, true) or fname:find("crosshair", 1, true)
		or fname:find("static_remnant", 1, true) or fname:find("stormspirit_remnant", 1, true) then
		return
	end
	if fname:find("mirana_arrow", 1, true)
		or fname:find("mirana_spell_arrow", 1, true)
		or fname:find("spell_arrow", 1, true)
		or (data.source and Entity.IsEntity(data.source) and NPC.GetUnitName and NPC.GetUnitName(data.source) == "npc_dota_hero_mirana") then
		return
	end
	if fname:find("base_attack", 1, true) or fname:match("_attack%.vpcf$") or ((not data.source) and fname:find("puck", 1, true)) then
		return
	end
	if fname:find("ringmaster_wheel", 1, true) or fname:find("wheel_of_wonder", 1, true) then
		if ui.dodge_turn_wheel and ui.dodge_turn_wheel:Get() then
			local wkey = "loc_" .. tostring(data.handle or (tostring(now) .. "_" .. tostring(math.floor(target_pos.x))))
			state.wheel_hazards[wkey] = {
				pos = H.copy_vec(target_pos),
				r = 600,
				active_at = impact_t - 0.12,
				expire_at = impact_t + 4.3,
				locked = true,
			}
		end
		return
	end
	local rad = (type(data.radius) == "number" and data.radius > 0) and data.radius
		or (fname:find("bex", 1, true) and 310 or 290)
	local lkey = data.handle or ("loc_" .. tostring(now) .. "_" .. tostring(math.floor(target_pos.x)) .. "_" .. tostring(math.floor(target_pos.y)))
	state.loc_projs[lkey] = {
		source = data.source,
		name = fname ~= "" and fname or "loc_proj",
		origin = origin and H.copy_vec(origin) or nil,
		target_pos = H.copy_vec(target_pos),
		speed = speed,
		radius = rad,
		created_t = now,
		impact_t = impact_t,
	}

	-- Clear cast-promoted fallback from the same caster so exact OnProjectileLoc landing point wins
	if data.source and Entity.IsEntity(data.source) then
		for k, di in pairs(state.delayed_impacts) do
			if di.caster and H.same_entity(di.caster, data.source) and (now - (di.created_t or 0)) <= 0.45 then
				state.delayed_impacts[k] = nil
			end
		end
	end

	H.dbg_throttled("dodge_loc_" .. tostring(fname ~= "" and fname or "anon"), 0.4,
		"Dodger loc proj: " .. tostring(fname ~= "" and fname or "loc_proj") .. " r=" .. tostring(math.floor(rad)) .. " eta=" .. string.format("%.2fs", impact_t - now))
end

function script.OnLinearProjectileDestroy(data)
	if not data or not data.handle then return end
	if state.orb and state.orb.handle == data.handle then
		state.orb = nil
	end
	state.linear_projs[data.handle] = nil
end

function script.OnUnitAnimation(data)
	if not ui.enable:Get() or not ui.auto_dodge:Get() or not ui.dodge_anim:Get() then return end
	if not data or not data.unit or not Entity.IsEntity(data.unit) then return end
	local me = H.get_me()
	if not me then return end
	if Entity.IsSameTeam(me, data.unit) or NPC.IsIllusion(data.unit) then return end
	if (Entity.IsBuilding and Entity.IsBuilding(data.unit))
		or (NPC.IsStructure and NPC.IsStructure(data.unit))
		or (NPC.IsLaneCreep and NPC.IsLaneCreep(data.unit)) then
		return
	end

	local ab = NPC.GetAbilityByActivity(data.unit, data.activity)
	if not ab then return end
	local aname = Ability.GetName(ab)
	if aname and aname:lower():find("assassinate", 1, true) then return end
	if aname == "centaur_hoof_stomp" then
		local mp = Entity.GetAbsOrigin(me)
		if mp then H.register_centaur_stomp(me, mp, data.unit, H.now(), nil, "anim") end
		return
	end
	local info = H.classify_enemy_cast(ab, aname)
	if not info then return end

	local raw_cp = (data.castpoint and data.castpoint > 0) and data.castpoint or (Ability.GetCastPoint(ab) or 0.3)
	local cp = math.max(0.04, raw_cp * (raw_cp <= 0.28 and 0.72 or 0.85))
	local delay = (info.delay and info.delay > 0.15) and info.delay or 0
	local idx = Entity.GetIndex(data.unit)
	state.anim_threats[idx] = {
		unit = data.unit,
		ab_name = aname,
		radius = info.r,
		dir = info.dir,
		min_cos = info.min_cos,
		delay = delay,
		aoe_r = info.aoe_r,
		hold_dur = info.hold_dur,
		hit_time = H.now() + cp + delay,
	}
	H.dbg_throttled("dodge_anim_" .. tostring(aname), 0.4,
		"Dodger anim threat: " .. tostring(aname) .. (info.dynamic and " [dyn]" or "") .. (delay > 0 and (" delay=" .. string.format("%.2f", delay)) or ""))
end

function script.OnUnitAnimationEnd(data)
	if not data or not data.unit then return end
	state.anim_threats[Entity.GetIndex(data.unit)] = nil
end

function script.OnModifierCreate(npc, mod)
	if not ui.enable:Get() or not npc or not mod then return end
	local me = H.get_me()
	if not me then return end
	local mn = Modifier.GetName(mod)
	if not mn or mn == "" then return end
	local mnl = mn:lower()
	local now = H.now()

	-- Track Storm Spirit Ball Lightning flight state (table keeps post-exit retry window)
	if mn == "modifier_storm_spirit_ball_lightning" and Entity.IsEntity(npc) and not Entity.IsSameTeam(me, npc) and not NPC.IsIllusion(npc) then
		local sb = state.storm_ball_units[npc]
		if type(sb) ~= "table" then
			state.storm_ball_units[npc] = { in_ball = true, wait_until = now + 4.5 }
		else
			sb.in_ball = true
			sb.wait_until = now + 4.5
		end
	end

	if not ui.auto_dodge:Get() then return end

	-- Case A: hostile latch / pull / delayed debuff applied directly onto Puck
	if H.same_entity(npc, me) then
		local caster = Modifier.GetCaster and Modifier.GetCaster(mod) or nil
		if caster and Entity.IsEntity(caster) and Entity.IsSameTeam(me, caster) then return end
		for i = 1, #K.MOD_DODGE_PATTERNS do
			local p = K.MOD_DODGE_PATTERNS[i]
			if mnl:find(p.pat, 1, true) then
				local die_t = Modifier.GetDieTime and Modifier.GetDieTime(mod) or 0
				local hit_t = p.immediate and (now + 0.02) or (now + (p.delay or 0.18))
				if die_t and die_t > now and die_t < hit_t then
					hit_t = die_t
				end
				state.mod_dodges[mn] = {
					mod_name = mn,
					hit_time = hit_t,
					pad = 0.26,
				}
				H.dbg_throttled("dodge_mod_" .. mnl, 0.4,
					"Dodger latch mod on Puck: " .. tostring(mn) .. " eta=" .. string.format("%.2fs", hit_t - now))
				break
			end
		end
		return
	end

	-- Case B: zero-cast-point AoE buff or Sand King Burrowstrike modifier on a nearby enemy
	if Entity.IsEntity(npc) and not Entity.IsSameTeam(me, npc) and not NPC.IsIllusion(npc) then
		local mp = Entity.GetAbsOrigin(me)
		local np = Entity.GetAbsOrigin(npc)
		if mnl:find("burrowstrike", 1, true) and mp and np and H.dist2d(mp, np) <= 1450 then
			H.register_sk_burrow(me, mp, npc, now, "modifier:" .. mnl)
		elseif mnl:find("resonant_pulse", 1, true) and mp and np and H.dist2d(mp, np) <= 580 then
			H.register_vs_pulse(me, mp, npc, now, "modifier:" .. mnl)
		elseif mnl:find("hoof_stomp", 1, true) and mp and np and H.dist2d(mp, np) <= 740 then
			local die_t = Modifier.GetDieTime and Modifier.GetDieTime(mod) or 0
			H.register_centaur_stomp(me, mp, npc, now, die_t, "mod:" .. mnl, mn)
		end
		if mp and np and H.dist2d(mp, np) <= 680 then
			for i = 1, #K.ENEMY_AURA_CAST_MODS do
				local p = K.ENEMY_AURA_CAST_MODS[i]
				if mnl:find(p.pat, 1, true) then
					local key = "mod_" .. tostring(Entity.GetIndex(npc)) .. "_" .. mnl
					state.delayed_impacts[key] = {
						follow_unit = npc,
						pos = H.copy_vec(np),
						r = p.r or 610,
						hit_time = now + (p.delay or 0.24),
						ab_name = mn,
						caster = npc,
						created_t = now,
					}
					H.dbg_throttled("dodge_emod_" .. mnl, 0.4,
						"Dodger enemy aura mod: " .. tostring(mn) .. " d=" .. tostring(math.floor(H.dist2d(mp, np))))
					break
				end
			end
		end
	end
end

function script.OnModifierDestroy(npc, mod)
	local me = Heroes.GetLocal()
	if not me or not npc or not mod then return end
	local mn = Modifier.GetName(mod)
	if not mn then return end

	if H.same_entity(npc, me) and mn == "modifier_puck_phase_shift" then
		local now = H.now()
		state.dodge_phase_until = 0
		state.dodge_release_until = 0
		state.last_dodge_phase_at = 0
		-- Zero-tick post-Phase-Shift defensive burst: reset throttles and pop defensive items immediately!
		state.last_self_item_at = 0
		state.last_neutral_save_at = 0
		state.post_phase_fast_until = now + 0.35
		if ui.enable:Get() and Entity.IsAlive(me) and not H.is_self_cycloned(me)
			and (not H.is_stealth_protected(me, now)) and (state.fountain_jaunt == nil) then
			local in_combo = (not Input.IsInputCaptured()) and (ui.combo_key:IsDown() or ui.coil_key:IsDown() or ui.poke_key:IsDown())
			H.try_self_items(me, now, true, in_combo, true)
			H.try_neutral_saves(me, in_combo, now, true, true)
		end
	elseif mn == "modifier_storm_spirit_ball_lightning" and ui.enable:Get()
		and Entity.IsEntity(npc) and not Entity.IsSameTeam(me, npc) and not NPC.IsIllusion(npc) then
		local now = H.now()
		local sb = state.storm_ball_units[npc]
		if type(sb) ~= "table" then
			state.storm_ball_units[npc] = { in_ball = false, wait_until = now + 3.5 }
		else
			sb.in_ball = false
			sb.wait_until = now + 3.5
		end
	end
end

function script.OnParticleCreate(data)
	if not ui.enable:Get() or not data then return end
	local pname = (data.fullName or data.name or ""):lower()
	if pname == "" then return end

	if data.index and ((ui.vis_orb and ui.vis_orb:Get()) or state.orb ~= nil)
		and pname:find("illusory_orb", 1, true)
		and not pname:find("end", 1, true) and not pname:find("hit", 1, true)
		and not pname:find("impact", 1, true) and not pname:find("explod", 1, true)
		and not pname:find("death", 1, true) and not pname:find("cast", 1, true)
		and not pname:find("destroy", 1, true) and not pname:find("jaunt", 1, true)
		and not pname:find("damage", 1, true) then
		local me = H.get_me()
		if me then
			local enemy_owned = (data.entity and Entity.IsEntity(data.entity) and not Entity.IsSameTeam(me, data.entity))
				or (data.entityForModifiers and Entity.IsEntity(data.entityForModifiers) and not Entity.IsSameTeam(me, data.entityForModifiers))
			if not enemy_owned then
				local now = H.now()
				for k, v in pairs(state.orb_particles) do
					if (now - (v.created_t or 0)) > 6.5 then
						state.orb_particles[k] = nil
					end
				end
				local raw_p = data.position
				local valid_p = (raw_p and (math.abs(raw_p.x) > 50 or math.abs(raw_p.y) > 50)) and H.copy_vec(raw_p) or nil
				local mp = Entity.GetAbsOrigin(me)
				local ref = (state.orb and (state.orb.pos or state.orb.origin)) or mp
				if (not valid_p) or (not ref) or H.dist2d(ref, valid_p) <= 480 then
					state.orb_particles[data.index] = {
						created_t = now,
						cp = nil,
						cand = valid_p and { [0] = H.copy_vec(valid_p) } or {},
						last_pos = valid_p,
						last_t = now,
						vel_pos = valid_p,
						vel_t = now,
					}
					if state.orb and not state.orb.prt_index then
						state.orb.prt_index = data.index
					end
				end
			end
		end
	end

	local want_pos = (ui.pos_threat_blink and ui.pos_threat_blink:Get()) or (ui.pos_anti_cluster_rift and ui.pos_anti_cluster_rift:Get())
	local want_dodge = ui.auto_dodge and ui.auto_dodge:Get()
	local want_wheel = want_dodge and ui.dodge_turn_wheel and ui.dodge_turn_wheel:Get()
	if (not want_pos) and (not want_dodge) then
		return
	end

	local matched_wheel = want_wheel and pname:find("ringmaster_wheel", 1, true)
		and not pname:find("cast", 1, true) and not pname:find("proj", 1, true)
		and not pname:find("trail", 1, true) and not pname:find("debuff", 1, true)
	local matched_hz = nil
	if want_pos then
		for i = 1, #K.PARTICLE_HAZARDS do
			if pname:find(K.PARTICLE_HAZARDS[i].pat, 1, true) then
				matched_hz = K.PARTICLE_HAZARDS[i]
				break
			end
		end
	end

	local matched_sk_burrow = want_dodge and pname:find("sandking_burrowstrike", 1, true)
		and not pname:find("end", 1, true) and not pname:find("dust", 1, true)
		and not pname:find("trail", 1, true) and not pname:find("ambient", 1, true)
	local matched_dg = nil
	if want_dodge then
		for i = 1, #K.PARTICLE_DODGE_PATTERNS do
			if pname:find(K.PARTICLE_DODGE_PATTERNS[i].pat, 1, true) then
				matched_dg = K.PARTICLE_DODGE_PATTERNS[i]
				break
			end
		end
	end

	if (not matched_hz) and (not matched_dg) and (not matched_wheel) and (not matched_sk_burrow) then return end

	local me = H.get_me()
	if not me then return end
	if data.entity and Entity.IsEntity(data.entity) and Entity.IsSameTeam(me, data.entity) then return end
	if data.entityForModifiers and Entity.IsEntity(data.entityForModifiers) and Entity.IsSameTeam(me, data.entityForModifiers) then return end

	local raw_pos = data.position
	local ent_pos = (data.entity and Entity.IsEntity(data.entity) and Entity.GetAbsOrigin(data.entity))
		or (data.entityForModifiers and Entity.IsEntity(data.entityForModifiers) and Entity.GetAbsOrigin(data.entityForModifiers))
		or nil
	local pos = raw_pos or ent_pos
	local now = H.now()

	if matched_sk_burrow then
		local mp_sk = Entity.GetAbsOrigin(me)
		local sk_ent = (data.entity and Entity.IsEntity(data.entity) and data.entity)
			or (data.entityForModifiers and Entity.IsEntity(data.entityForModifiers) and data.entityForModifiers)
			or nil
		if (not sk_ent) and pos then
			for u, tr in pairs(state.enemies) do
				if tr.alive and not tr.dormant and tr.pos and H.dist2d(tr.pos, pos) <= 180 then
					local un = NPC.GetUnitName and NPC.GetUnitName(u) or ""
					if un == "npc_dota_hero_sand_king" then
						sk_ent = u
						break
					end
				end
			end
		end
		if sk_ent and mp_sk then
			H.register_sk_burrow(me, mp_sk, sk_ent, now, "particle")
		end
	end

	if matched_wheel then
		local has_locked_near = false
		local wpos = (raw_pos and (math.abs(raw_pos.x) > 1 or math.abs(raw_pos.y) > 1)) and H.copy_vec(raw_pos) or nil
		for k, v in pairs(state.wheel_hazards) do
			if now > (v.expire_at or 0) then
				state.wheel_hazards[k] = nil
			elseif v.locked and v.pos and ((not wpos) or H.dist2d(v.pos, wpos) <= 400) then
				has_locked_near = true
			end
		end
		if not has_locked_near then
			local wkey = data.index or ("wheel_" .. tostring(now))
			state.wheel_hazards[wkey] = {
				pos = wpos,
				r = 600,
				active_at = now - 0.05,
				expire_at = now + 4.3,
				locked = wpos ~= nil,
			}
		end
	end

	if matched_hz and pos then
		local cnt = 0
		for k, v in pairs(state.particle_hazards) do
			if now > (v.expire_at or 0) then
				state.particle_hazards[k] = nil
			else
				cnt = cnt + 1
			end
		end
		if cnt < 24 then
			local key = data.index or (matched_hz.pat .. "_" .. tostring(math.floor(pos.x)) .. "_" .. tostring(math.floor(pos.y)))
			state.particle_hazards[key] = { pos = H.copy_vec(pos), r = matched_hz.r, expire_at = now + matched_hz.dur }
		end
	end

	if matched_dg then
		local dname = matched_dg.name or matched_dg.pat
		local dpos = matched_dg.skip_entity_pos and raw_pos or pos
		local valid_pos = (dpos and (math.abs(dpos.x) > 1 or math.abs(dpos.y) > 1)) and H.copy_vec(dpos) or nil
		local dcnt = 0
		local recent_dup = nil
		for k, v in pairs(state.particle_dodges) do
			if now > ((v.hit_time or 0) + 0.16) then
				state.particle_dodges[k] = nil
			else
				dcnt = dcnt + 1
				if v.name == dname and (now - (v.created_t or 0)) <= 0.40 then
					recent_dup = v
				end
			end
		end
		if recent_dup then
			if (not recent_dup.pos) and valid_pos then
				recent_dup.pos = valid_pos
			end
		elseif dcnt < 24 then
			local key = data.index or ("pd_" .. matched_dg.pat .. "_" .. tostring(now))
			state.particle_dodges[key] = {
				pos = valid_pos,
				r = matched_dg.r,
				name = dname,
				created_t = now,
				hit_time = now + (matched_dg.delay or 0.45),
			}
			if valid_pos then
				H.dbg_throttled("dodge_prt_" .. tostring(dname), 0.45,
					"Dodger particle: " .. tostring(dname) .. " eta=" .. string.format("%.2fs", matched_dg.delay or 0.45))
			end
		end
	end
end

function script.OnParticleUpdate(data)
	if not data or not data.index then return end
	if state.orb_particles and state.orb_particles[data.index] then
		H.handle_orb_particle_update(data.index, data.controlPoint, data.position, H.now())
	end
	local wh = state.wheel_hazards[data.index]
	local pd = state.particle_dodges[data.index]
	if (not wh) and (not pd or pd.pos) then return end
	if data.controlPoint ~= 0 and data.controlPoint ~= 1 then return end
	local p = data.position
	if not p or (math.abs(p.x) < 1 and math.abs(p.y) < 1) then return end
	-- Reject radius/color control points on CP1 (e.g. Vector(320, 0, 0))
	if data.controlPoint == 1 and (math.abs(p.y) < 5 or (math.abs(p.x) < 400 and math.abs(p.y) < 400)) then
		return
	end
	if wh and (not wh.locked) and (not wh.pos) then
		wh.pos = H.copy_vec(p)
		wh.locked = true
	end
	if pd and not pd.pos then
		pd.pos = H.copy_vec(p)
	end
end

function script.OnParticleUpdateEntity(data)
	if not data or not data.index then return end
	if not (state.orb_particles and state.orb_particles[data.index]) then return end
	local p = data.position or (data.entity and Entity.IsEntity(data.entity) and Entity.GetAbsOrigin(data.entity))
	if p then
		H.handle_orb_particle_update(data.index, data.controlPoint, p, H.now())
	end
end

function script.OnParticleDestroy(data)
	if not data or not data.index or not state.orb_particles then return end
	state.orb_particles[data.index] = nil
end

if type(H.migrate_escape_items_once) == "function" then H.migrate_escape_items_once() end
if type(H.migrate_interrupt_coil_once) == "function" then H.migrate_interrupt_coil_once() end
if type(H.migrate_exit_hp_385) == "function" then H.migrate_exit_hp_385() end

return script
