extends Node
## Pruebas automáticas del corte vertical (simulan la entrada del jugador).
##   godot --headless --path . res://tests/TestRunner.tscn
## (en tiempo real: el hit-stop se mide con el reloj real, no usar --fixed-fps)
## Imprime OK/FALLO por prueba y termina con código 0 si todo pasa.

const IN := preload("res://autoloads/InputSetup.gd")
var main: Node
var gv3: MechaController
var results: Array[String] = []
var failures: int = 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	# Semilla fija: el botín y los eventos aleatorios salen igual en local y en CI.
	seed(20261211)
	main = (load("res://scenes/Main.tscn") as PackedScene).instantiate()
	add_child(main)
	await _frames(10)
	gv3 = main.get_node("GV3") as MechaController
	# Las pruebas anteriores a E7 miden tiempos con el plegado de 0,6 s; las de E7 usan el valor del juego.
	gv3.fold_duration = 0.6
	# Despejar el área: GV-3 en una zona abierta, enemigos lejos salvo cuando se prueban
	_park_enemies()
	# MOBA es el preset por defecto en instalaciones nuevas; las pruebas antiguas
	# asumen Clásico de arranque (las del esquema MOBA lo activan ellas mismas).
	Settings.touch_layout.apply_preset(TouchLayout.Preset.CLASSIC)
	Settings.touch_layout.ui_scale = 1.0
	# Solo un grupo (desarrollo): GODOT_TEST_ONLY=tactil ejecuta solo las pruebas nuevas.
	if OS.get_environment("GODOT_TEST_ONLY") != "":
		for g: String in OS.get_environment("GODOT_TEST_ONLY").split(","):   # varios: grupo1,grupo2
			await _run_only(g)
		_finish()
		return

	await _test_walk()
	await _test_quick_boost()
	await _test_jump_and_hover()
	await _test_transform_and_flight()
	await _test_transform_boost_cancel()
	await _test_primary_and_heat()
	await _test_secondary_hitstop_and_damage()
	await _test_soft_lock()
	await _test_enemy_shooter_hits_player()
	await _test_stagger_and_cancel()
	# --- v2 ---
	await _test_thrust_cleanup()
	await _test_melee_combo()
	await _test_melee_cancel_window()
	await _test_e13_shot_cancel()
	await _test_e13_melee_cancel()
	await _test_e13_landing()
	await _test_e19_guns_cannot_swing()
	await _test_e19_ally_swaps()
	await _test_chassis_switch()
	await _test_specials()
	await _test_upgrades()
	await _test_zombie_roles()
	await _test_wave_and_upgrade_flow()
	# --- v3 (GB4) ---
	await _test_heavy_tree()
	await _test_charged_heavy()
	await _test_aerial_and_plunge()
	await _test_juggle_and_break()
	await _test_parts_build()
	await _test_full_burst()
	# --- v3.1: los 4 se transforman ---
	await _test_all_vehicles()
	await _test_gv3_guardian()
	# --- v3.2: HUD limpio y lectura en horda ---
	await _test_hud_readability()
	# --- v3.3: modelos .glb modulares ---
	await _test_glb_models()
	# --- v3.4: pausa, ajustes e IGNIS-01 ---
	await _test_pause_menu()
	await _test_settings_persist()
	await _test_ignis_fighter()
	await _test_combo_flow()
	# --- Vertical slice · Etapa 1: métricas de partida ---
	await _test_match_stats()
	await _test_stats_persist()
	# --- Vertical slice · Etapa 2: pulido del GV-3 ---
	await _test_hit_feel()
	await _test_hitstop_budget()
	await _test_combo_reloop()
	await _test_camera_wall()
	await _test_trail_arc()
	await _test_combat_readability()
	# --- Etapa 3: armas con retroceso, salva/temperatura y vehículo ---
	await _test_weapon_recoil()
	await _test_salvo()
	await _test_heat_purge()
	await _test_vehicle_trails()
	await _test_ram_dash()
	# --- Etapa 4: peso y carga del armado ---
	await _test_load_formula()
	await _test_load_applied()
	await _test_load_auto_salvage()
	await _test_load_floor_and_stats()
	await _test_stress()
	await _test_touch_controls()
	# --- Etapa 4.5: táctil pro ---
	await _test_touch_layout_screens()
	await _test_touch_layout_save_and_editor()
	await _test_touch_gestures()
	await _test_touch_pad_and_haptics()
	# --- Chasis Kage-Pyro (Shinobi-07) ---
	await _test_kage_identity()
	await _test_kage_shurikens()
	await _test_kage_fusion()
	await _test_kage_inferno()
	await _test_kage_samurai()
	# --- Chasis M-9 Valkyr ---
	await _test_m9_identity()
	await _test_m9_forms()
	await _test_m9_weapons()
	await _test_m9_berserker()
	# --- Etapa 4.6: hangar estilo GB4 ---
	await _test_hangar_layout()
	await _test_hangar_start_flow()
	await _test_hangar_between_waves()
	await _test_swap_mid_wave()
	# --- Etapa 4.7: planeador kunai y helicóptero real del M-9 ---
	await _test_kage_glider()
	await _test_m9_heli_form()
	# --- Salto visual · Fase A: entorno, shaders e iluminación ---
	await _test_arena_collision_unchanged()
	await _test_arena_multimesh_data()
	await _test_arena_industrial_budget()
	await _test_arena_no_new_lights()
	await _test_arena_environment()
	await _test_stressbench_metrics()
	# --- Salto visual · Fase B: perfiles, optimización y pulido del mecha ---
	await _test_quality_profiles()
	await _test_quality_detect_and_persist()
	await _test_projectile_pool_cap()
	await _test_hull_heat_cache()
	await _test_ground_sparks()
	# --- Controles táctiles estilo MOBA (Wild Rift) ---
	await _test_moba_layout_screens()
	await _test_moba_wheel_gestures()
	await _test_moba_auto_melee_priority()
	await _test_moba_context_forms()
	await _test_moba_form_selector()
	await _test_moba_purge_lock_indicator()
	await _test_sprint_dash_keys()
	await _test_slash_key()
	await _test_moba_jump_button()
	# --- Etapa 4.9a: vuelo con inercia, postura y cámara ---
	await _run_only("vuelo")
	# --- UI: escalado de ventana/resolución y alineación del puntero ---
	await _test_ui_resolution_math()
	await _test_ui_resolution_persist()
	await _test_ui_pointer_alignment()
	await _test_ui_touch_click_alignment()
	await _test_ui_popup_alignment()
	await _test_ui_no_blockers_after_close()
	# --- UI escalado · Fase B: perfiles de calidad con Ultra ---
	await _test_calidad_profiles_increase()
	await _test_calidad_ultra_persist()
	await _test_calidad_web_on_ultra()
	await _test_calidad_hot_switch()
	await _test_calidad_fx_caps()
	await _test_calidad_restart_scene()
	await _test_calidad_web_resolution()
	await _test_calidad_menu_live()
	# --- Etapa Modelos M1+M2: HullMesh, fusión por pivote, GV-3 y runner nuevos ---
	await _test_modelos_hullmesh()
	await _test_modelos_merge_chassis()
	await _test_modelos_hull_material()
	await _test_modelos_merge_zombies()
	await _test_enemy_models()
	await _test_enemy_models_own()
	await _test_t1_loft_outward()
	await _test_t1_jet_v2_contract()
	await _test_t1_fold_to_jet()
	await _test_t1_fold_back_and_cancel()
	await _test_t1_gerwalk()
	await _test_t2_bicycle_model()
	await _test_t2_brake_then_reverse()
	await _test_t2_reverse_steering()
	await _test_t2_suspension_landing()
	await _test_t2_tracks_pivot()
	await _test_t3_armor()
	await _test_t4_sculpt()
	await _test_t4_fold_all_chassis()
	await _test_t4_bike_fold_ingame()
	# --- N1 multijugador ---
	await _test_red_codec()
	await _test_red_input_edges()
	await _test_red_host_remote_mecha()
	await _test_red_client_puppets()
	await _test_red_cosmetic_shot()
	await _test_red_online_no_pause()
	await _test_red_room_code()
	await _test_red_online_page()
	# --- E1: estabilidad y 60 Hz ---
	await _run_only("estabilidad")
	await _run_only("graficos")
	await _run_only("jefe")
	await _run_only("escuadra")
	await _run_only("mecha_real")
	await _run_only("mecha_forma")
	await _run_only("zonas")
	await _run_only("deslizar")
	await _run_only("sonido")
	await _run_only("cuerpo")
	await _run_only("comandos")
	await _run_only("nivel")
	await _run_only("canones")
	await _run_only("propulsion")
	await _run_only("peso")
	await _run_only("misiones")
	await _run_only("guerra")
	await _run_only("rendimiento")
	await _run_only("resistencia")
	await _run_only("combate")
	await _run_only("impacto")
	await _run_only("piezas")
	await _run_only("vistas")

	await _test_arcade_suite()
	_finish()

func _finish() -> void:
	print("\n========== RESULTADOS ==========")
	for r: String in results:
		print(r)
	print("Fallos: %d de %d" % [failures, results.size()])
	get_tree().quit(1 if failures > 0 else 0)

func _run_only(group: String) -> void:
	match group:
		"misiones":
			_test_map_routes()
			await _test_map_breakables()
			await _test_enemy_goes_around()
			await _test_strays_recalled()
			await _test_drones_pass_towers()
			await _test_mission_defend()
			await _test_mission_chase()
			await _test_mission_beacons()
			await _test_mission_sweep()
			await _test_sky_and_walls()
			_test_far_city()
			await _test_boss_stages()
			await _test_boss_cinema()
			await _test_pilot_profile()
			await _test_workshop()
			_test_radio_and_music()
			await _test_radio_below_coach()
		"guerra":
			await _test_war_shots()
			await _test_war_blade()
		"resistencia":
			await _test_endurance_run()
			await _test_endurance_hangar()
			await _test_leaderboard_client()
			await _test_endurance_result_ui()
		"equipo":
			await _test_arcade_suite()
		"nivel":
			await _test_level_victory()
			await _test_level_resume_and_hangar()
			await _test_level_tutorial()
			await _test_level_telemetry()
			await _test_level_online_guest()
		"canones":
			await _test_guns_by_design()
			await _test_guns_arc()
			await _test_guns_trigger()
			await _test_guns_abilities()
		"propulsion":
			await _test_sprint_every_form()
			await _test_jets_from_nozzles()
			await _test_afterburner_feel()
		"rendimiento":
			await _test_perf_rig()
			await _test_perf_static()
			_test_perf_sparks()
			_test_perf_warmup()
		"comandos":
			await _test_android_back()
			_test_cmd_lists()
			_test_cmd_from_input_map()
			await _test_cmd_panel()
			await _test_cmd_moves_screen()
			await _test_cmd_touch_guide()
			await _test_cmd_touch_brake()
			await _test_cmd_titan_finisher()
			await _test_pad_menus()
		"cuerpo":
			_test_e8_same_figure()
			_test_e8_no_shrink()
			await _test_e8_ingame()
		"sonido":
			_test_e7_sound_bank()
			await _test_e7_voice_limit()
			await _test_e7_fold_stages()
			await _test_e7_heli_fold()
			await _test_e7_loops()
		"piezas":
			await _test_e17_dual_fire()
			await _test_e17_arm_off()
			await _test_e17_leg()
			await _test_e17_skill_charge()
			await _test_e17_net_limbs()
		"combate":
			await _test_e14_missile_flight()
			await _test_e14_multi_lock()
			await _test_e14_ammo()
			await _test_e14_combo_poses()
			await _test_e14_low_bounce()
		"impacto":
			await _test_e16_smoke_and_dome()
			await _test_e16_boss_wreck()
			await _test_e16_jets()
			await _test_e16_air_chain()
			await _test_e16_chain_rules()
			await _test_e16_boss_camera()
		"sobrio":
			await _test_e16_jets()
			await _test_e19_guns_cannot_swing()
			await _test_e19_ally_swaps()
		"vistas":
			await _test_e18_shot_both_views()
			await _test_e18_view_change()
			await _test_e18_no_sickness()
		"caminar":
			await _test_walk()
			await _test_quick_boost()
			await _test_jump_and_hover()
		"ritmo":
			await _test_melee_cancel_window()
			await _test_e13_shot_cancel()
			await _test_e13_melee_cancel()
			await _test_e13_landing()
		"peso":
			await _test_e11_nobody_flies()
			await _test_e11_leap_low()
			await _test_e11_crush_and_turn()
			await _test_e11_land_on_horde()
			await _test_e11_cockpit_kinds()
			await _test_e11_figures()
			await _test_knockdown_and_rise()
			await _test_pounce_warns()
			await _test_melee_heft()
			await _test_drone_stays_inside()
			await _test_drone_freed_firing()
		"deslizar":
			await _test_e6_steps_then_skate()
			await _test_e6_sprint_skate()
			await _test_e6_skid_and_release()
			await _test_e6_all_chassis()
		"zonas":
			_test_e5_gv3_model()
			_test_e7_same_figure()
			await _test_e7_guardian_alive()
			await _test_e7_jet_damage()
			_test_e6_blender_mechs()
			await _test_e6_pauldrons_stay()
			await _test_e5_zone_damage()
			await _test_e5_zone_repair_and_death()
			await _test_e5_particles_start()
			_test_e5_style_shaders()
		"mecha_real":
			await _test_e4_arms_forward_and_aim()
			await _test_e4_hips_follow_travel()
			await _test_e4_feet_planted()
			await _test_e4_pose_continuity()
			await _test_e4_touch_rail()
			_test_e4_layout_migration()
			await _test_e4_touch_hud_no_keys()
		"mecha_forma":
			_test_e4_shoulders_joined()
			await _test_e4_skirts_and_nozzles()
			await _test_e4_boost_ramp()
		"jefe":
			await _test_e3_boss_parts()
			await _test_e3_boss_attacks()
			await _test_e3_boss_wave()
		"escuadra":
			await _test_e3_squad_fights()
			await _test_e3_squad_quiet()
		"graficos":
			_test_e2_silhouettes()
			await _test_e2_flash_pool()
		"estabilidad":
			_test_e1_governor()
			_test_e1_trim()
			await _test_e1_run_save()
			await _test_e1_single_death()
			await _test_e1_prewarm()
			await _test_e1_far_anim()
		"tactil":
			await _test_touch_controls()
			await _test_touch_layout_screens()
			await _test_touch_layout_save_and_editor()
			await _test_touch_gestures()
			await _test_touch_pad_and_haptics()
		"kage":
			await _test_kage_identity()
			await _test_kage_shurikens()
			await _test_kage_fusion()
			await _test_kage_inferno()
			await _test_kage_samurai()
		"m9":
			await _test_m9_identity()
			await _test_m9_forms()
			await _test_m9_weapons()
			await _test_m9_berserker()
		"hangar":
			await _test_hangar_layout()
			await _test_hangar_start_flow()
			await _test_hangar_between_waves()
			await _test_swap_mid_wave()
		"planeador":
			await _test_kage_glider()
			await _test_m9_heli_form()
			await _test_kage_fusion()
		"visual":
			await _test_arena_collision_unchanged()
			await _test_arena_multimesh_data()
			await _test_arena_industrial_budget()
			await _test_arena_no_new_lights()
			await _test_arena_environment()
			await _test_stressbench_metrics()
		"moba":
			await _test_moba_layout_screens()
			await _test_moba_wheel_gestures()
			await _test_moba_auto_melee_priority()
			await _test_moba_context_forms()
			await _test_moba_form_selector()
			await _test_moba_purge_lock_indicator()
			await _test_sprint_dash_keys()
			await _test_slash_key()
			await _test_moba_jump_button()
		"tecla_f":
			await _test_slash_key()
		"vuelo":
			await _test_flight_inertia()
			await _test_boost_momentum()
			await _test_flight_mass_load()
			await _test_air_pose()
			await _test_flight_camera()
			await _test_flight_fx()
		"ui":
			await _test_ui_resolution_math()
			await _test_ui_resolution_persist()
			await _test_ui_pointer_alignment()
			await _test_ui_touch_click_alignment()
			await _test_ui_popup_alignment()
			await _test_ui_no_blockers_after_close()
		"enemigos":
			await _test_enemy_models()
			await _test_enemy_models_own()
		"modelos":
			await _test_modelos_hullmesh()
			await _test_modelos_merge_chassis()
			await _test_modelos_hull_material()
			await _test_modelos_merge_zombies()
		"transformacion":
			await _test_t1_loft_outward()
			await _test_t1_jet_v2_contract()
			await _test_t1_fold_to_jet()
			await _test_t1_fold_back_and_cancel()
			await _test_t1_gerwalk()
		"vehiculos":
			await _test_t2_bicycle_model()
			await _test_t2_brake_then_reverse()
			await _test_t2_reverse_steering()
			await _test_t2_suspension_landing()
			await _test_t2_tracks_pivot()
		"modelos3":
			await _test_t3_armor()
			await _test_t4_sculpt()
			await _test_t4_fold_all_chassis()
			await _test_t4_bike_fold_ingame()
		"red":
			await _test_red_codec()
			await _test_red_input_edges()
			await _test_red_host_remote_mecha()
			await _test_red_client_puppets()
			await _test_red_cosmetic_shot()
			await _test_red_online_no_pause()
			await _test_red_room_code()
			await _test_red_online_page()
		"calidad":
			await _test_calidad_profiles_increase()
			await _test_calidad_ultra_persist()
			await _test_calidad_web_on_ultra()
			await _test_calidad_hot_switch()
			await _test_calidad_fx_caps()
			await _test_calidad_restart_scene()
			await _test_calidad_web_resolution()
			await _test_calidad_menu_live()
		"perfiles":
			await _test_quality_profiles()
			await _test_quality_detect_and_persist()
			await _test_projectile_pool_cap()
			await _test_hull_heat_cache()
			await _test_ground_sparks()

# ---------------------------------------------------------------------
func _gfm() -> Node:
	return get_tree().root.get_node("/root/GameFeelManager")

func _check(name: String, ok: bool, detail: String) -> void:
	results.append("%s  %s  (%s)" % ["OK   " if ok else "FALLO", name, detail])
	if not ok:
		failures += 1

func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame

func _seconds(s: float) -> void:
	await _frames(int(ceil(s * 60.0)))

## E19: la espada solo golpea con su equipo. Las pruebas de golpes lo sacan solas; la regla en sí se
## comprueba en _test_e19_guns_cannot_swing, que pulsa las acciones a mano.
func _arm_for(action: StringName) -> void:
	if action == IN.MELEE or action == IN.HEAVY:
		gv3.loadout.set_loadout(Loadout.Set.BLADE)

func _press(action: StringName, s: float) -> void:
	_arm_for(action)
	Input.action_press(action)
	await _seconds(s)
	Input.action_release(action)

func _tap(action: StringName) -> void:
	_arm_for(action)
	Input.action_press(action)
	await _frames(2)
	Input.action_release(action)

func _release_all() -> void:
	for a: StringName in InputMap.get_actions():
		if not String(a).begins_with("ui_"):
			Input.action_release(a)

func _reset_gv3(pos: Vector3 = Vector3(-80.0, 0.0, 95.0)) -> void:
	_release_all()
	gv3.global_position = pos
	gv3.velocity = Vector3.ZERO
	gv3.energy = gv3.max_energy
	gv3.health = gv3.max_health
	gv3.complete_transform(MechaController.Mode.ROBOT)
	gv3.loadout.set_loadout(Loadout.Set.GUNS)
	gv3.camera_rig.yaw = 0.0
	gv3.camera_rig.pitch = 0.0
	gv3.reset_physics_interpolation()
	gv3.state_machine.transition_to(&"Idle")
	await _frames(20)

func _enemy(name: String) -> DummyEnemy:
	return main.get_node("Enemies/" + name) as DummyEnemy

func _park_enemies() -> void:
	for e: Node in main.get_node("Enemies").get_children():
		(e as Node3D).process_mode = Node.PROCESS_MODE_DISABLED
		(e as Node3D).global_position += Vector3(0.0, -500.0, 0.0)

func _activate(name: String, pos: Vector3) -> DummyEnemy:
	var e := _enemy(name)
	e.global_position = pos
	e.velocity = Vector3.ZERO
	e.process_mode = Node.PROCESS_MODE_INHERIT
	e.reset_physics_interpolation()
	return e

# ---------------------------------------------------------------------
func _test_walk() -> void:
	await _reset_gv3()
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(0.12)
	var early: float = gv3.horizontal_speed()
	await _seconds(1.0)
	var top: float = gv3.horizontal_speed()
	Input.action_release(IN.MOVE_FORWARD)
	await _seconds(0.6)
	var stopped: float = gv3.horizontal_speed()
	_check("Caminar: acelera con peso, alcanza velocidad y frena",
		early < top * 0.75 and absf(top - gv3.walk_speed) < 1.0 and stopped < 0.5,
		"0,12 s: %.1f m/s · máx: %.1f m/s · al soltar: %.1f m/s" % [early, top, stopped])

func _test_quick_boost() -> void:
	await _reset_gv3()
	var start: Vector3 = gv3.global_position
	var e0: float = gv3.energy
	Input.action_press(IN.MOVE_RIGHT)
	await _tap(IN.QUICK_BOOST)
	var state_now: StringName = gv3.state_machine.current_name()
	await _seconds(0.3 - 2.0 / 60.0)
	Input.action_release(IN.MOVE_RIGHT)
	var d: float = Vector2(gv3.global_position.x - start.x, gv3.global_position.z - start.z).length()
	_check("Quick Boost: ~12 m en ~0,3 s en la dirección pulsada",
		state_now == &"QuickBoost" and absf(d - gv3.boost_distance) < 1.5 and gv3.global_position.x > start.x,
		"recorrió %.2f m · energía %d → %d" % [d, int(e0), int(gv3.energy)])

func _test_jump_and_hover() -> void:
	await _reset_gv3()
	await _tap(IN.JUMP_ASCEND)
	await _seconds(0.35)
	var jump_h: float = gv3.global_position.y
	Input.action_press(IN.JUMP_ASCEND)
	await _seconds(1.2)
	var hover_h: float = gv3.global_position.y
	var e_used: bool = gv3.energy < gv3.max_energy - 10.0
	Input.action_release(IN.JUMP_ASCEND)
	await _seconds(2.5)
	_check("Salto + propulsión sostenida y aterrizaje",
		jump_h > 3.0 and hover_h > jump_h and e_used and gv3.is_on_floor(),
		"altura salto %.1f m · con propulsión %.1f m · en suelo: %s" % [jump_h, hover_h, gv3.is_on_floor()])

func _test_transform_and_flight() -> void:
	await _reset_gv3()
	await _tap(IN.TRANSFORM)
	var during: StringName = gv3.state_machine.current_name()
	await _seconds(gv3.transform_duration + 0.1)
	var after: StringName = gv3.state_machine.current_name()
	var jet: bool = gv3.mode == MechaController.Mode.JET
	Input.action_press(IN.MOVE_FORWARD)
	Input.action_press(IN.JUMP_ASCEND)
	await _seconds(2.5)
	var speed: float = gv3.horizontal_speed()
	var alt: float = gv3.global_position.y
	Input.action_release(IN.JUMP_ASCEND)
	Input.action_release(IN.MOVE_FORWARD)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.1)
	var back: bool = gv3.mode == MechaController.Mode.ROBOT
	_check("Transformación a caza, vuelo rápido y regreso a robot",
		during == &"Transform" and after == &"FlightMode" and jet and speed > gv3.walk_speed * 2.0 and alt > 10.0 and back,
		"estado %s→%s · vel. caza %.0f m/s (robot %.0f) · altura %.0f m" % [during, after, speed, gv3.walk_speed, alt])
	await _seconds(2.0)

func _test_transform_boost_cancel() -> void:
	await _reset_gv3()
	await _tap(IN.TRANSFORM)
	await _seconds(0.1)
	await _tap(IN.QUICK_BOOST)
	var st: StringName = gv3.state_machine.current_name()
	_check("Quick Boost cancela la transformación y la completa",
		st == &"QuickBoost" and gv3.mode == MechaController.Mode.JET,
		"estado %s · modo %s" % [st, "CAZA" if gv3.mode == MechaController.Mode.JET else "ROBOT"])
	await _seconds(0.5)

func _test_primary_and_heat() -> void:
	await _reset_gv3()
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	Input.action_press(IN.FIRE_PRIMARY)
	await _seconds(1.0)
	var heat_after_1s: float = w.heat
	await _seconds(3.0)
	var over: bool = w.overheated
	Input.action_release(IN.FIRE_PRIMARY)
	await _seconds(3.0)
	_check("Ráfaga: calor sube, se sobrecalienta y se recupera",
		heat_after_1s > 20.0 and over and not w.overheated,
		"calor a 1 s: %.0f%% · sobrecalentado: %s · recuperado: %s" % [heat_after_1s, over, not w.overheated])

func _test_secondary_hitstop_and_damage() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 55.0))
	await _frames(10)
	var hp0: float = e.health
	var saw_hitstop: Array[bool] = [false]
	var cb := func(_d: float) -> void: saw_hitstop[0] = true
	_gfm().hitstop_started.connect(cb)
	var pos0: Vector3 = e.global_position
	Input.action_press(IN.FIRE_SECONDARY)
	await _frames(3)
	Input.action_release(IN.FIRE_SECONDARY)
	await _seconds(1.0)
	_gfm().hitstop_started.disconnect(cb)
	var pushed: float = Vector2(e.global_position.x - pos0.x, e.global_position.z - pos0.z).length()
	_check("Cañón: daño pesado, hit-stop, empuje y el tiempo vuelve a 1,0",
		e.health < hp0 - 100.0 and saw_hitstop[0] and is_equal_approx(Engine.time_scale, 1.0) and pushed > 1.0,
		"vida %d → %d · hit-stop: %s · empuje %.1f m · time_scale %.2f" % [int(hp0), int(e.health), saw_hitstop[0], pushed, Engine.time_scale])
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.global_position += Vector3(0.0, -500.0, 0.0)

func _test_soft_lock() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var e := _activate("Enemy_Static", Vector3(-74.0, 0.0, 30.0))  # ~5° fuera del centro
	await _frames(10)
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	await _frames(5)
	var soft: bool = w.target == e
	var hp0: float = e.health
	Input.action_press(IN.FIRE_PRIMARY)
	await _seconds(1.0)
	Input.action_release(IN.FIRE_PRIMARY)
	await _seconds(0.5)
	await _tap(IN.LOCK_ON)
	await _frames(3)
	var hard: bool = w.hard_lock
	await _tap(IN.LOCK_ON)
	_check("Apuntado asistido: detecta en el cono, corrige los disparos y fija",
		soft and e.health < hp0 - 60.0 and hard,
		"blanco suave: %s · daño con ráfaga: %d · fijación: %s" % [soft, int(hp0 - e.health), hard])
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.global_position += Vector3(0.0, -500.0, 0.0)

func _test_enemy_shooter_hits_player() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 95.0))
	var e := _activate("Enemy_Shooter", Vector3(20.0, 0.0, 30.0))
	e.set(&"_fire_t", 0.8)
	var hits: Array[Vector3] = []
	var cb := func(_a: float, src: Vector3) -> void: hits.append(src)
	_gfm().player_damaged.connect(cb)
	var hp0: float = gv3.health
	await _seconds(3.5)
	_gfm().player_damaged.disconnect(cb)
	var from_ok: bool = not hits.is_empty() and hits[0].z < gv3.global_position.z
	_check("Disparador: aviso, proyectil lento, daño y origen para el indicador",
		gv3.health < hp0 and from_ok,
		"blindaje %d → %d · impactos %d · origen z=%.0f" % [int(hp0), int(gv3.health), hits.size(), hits[0].z if not hits.is_empty() else 0.0])
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.global_position += Vector3(0.0, -500.0, 0.0)

func _test_stagger_and_cancel() -> void:
	await _reset_gv3()
	gv3.take_damage(200.0, gv3.global_position + Vector3(0, 4, -3), Vector3(0, 2, 12), true, gv3.global_position + Vector3(0, 0, -30))
	await _frames(2)
	var staggered: bool = gv3.state_machine.current_name() == &"Stagger"
	await _seconds(gv3.stagger_cancel_after + 0.05)
	await _tap(IN.QUICK_BOOST)
	var cancelled: bool = gv3.state_machine.current_name() == &"QuickBoost"
	_check("Aturdimiento por golpe fuerte y cancelación con Quick Boost",
		staggered and cancelled, "stagger: %s · cancelado con boost: %s" % [staggered, cancelled])
	await _seconds(0.5)

# =====================================================================
# Pruebas v2
# =====================================================================
func _test_thrust_cleanup() -> void:
	await _reset_gv3()
	await _tap(IN.QUICK_BOOST)
	await _seconds(0.1)
	var during: float = gv3.thrust_target()
	await _seconds(1.0)
	var after: float = gv3.thrust_target()
	var loop_off_after_boost: bool = not gv3.is_loop_playing(&"SFX_ThrusterLoop")
	# Transformación interrumpida por aturdimiento: debe completarse y liberar empuje.
	await _tap(IN.TRANSFORM)
	await _seconds(0.1)
	gv3.take_damage(300.0, gv3.global_position + Vector3(0, 4, -3), Vector3(0, 0, 10), true)
	await _frames(2)
	var st: StringName = gv3.state_machine.current_name()
	await _seconds(1.5)
	var no_hang: bool = gv3.thrust_target() <= 0.75 and not gv3._transforming
	_check("Limpieza: empuje y bucle del propulsor se liberan al salir de cada estado",
		during > 0.5 and after == 0.0 and loop_off_after_boost and st == &"Stagger" and no_hang,
		"empuje en boost %.1f → %.1f · bucle apagado: %s · transformación interrumpida→%s, sin colgar: %s" % [during, after, loop_off_after_boost, st, no_hang])

func _melee() -> MeleeSystem:
	return gv3.get_node("MeleeSystem") as MeleeSystem

func _test_melee_combo() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 86.0))
	e.health = e.max_health
	await _frames(5)
	var hp0: float = e.health
	var seen: Array[int] = []
	var cb := func(i: int) -> void: seen.append(i)
	_melee().combo_changed.connect(cb)
	var stops: Array[bool] = [false]
	var cb2 := func(_d: float) -> void: stops[0] = true
	GameFeelManager.hitstop_started.connect(cb2)
	for k: int in 3:
		await _tap(IN.MELEE)
		await _seconds(0.22)
	await _seconds(1.0)
	_melee().combo_changed.disconnect(cb)
	GameFeelManager.hitstop_started.disconnect(cb2)
	_check("Espada: combo de 3 golpes encadenados, daño y hit-stop",
		seen == [0, 1, 2] and e.health < hp0 - 150.0 and stops[0] and is_equal_approx(Engine.time_scale, 1.0),
		"golpes %s · vida %d → %d · hit-stop %s" % [seen, int(hp0), int(e.health), stops[0]])
	_park(e)

func _test_melee_cancel_window() -> void:
	await _reset_gv3()
	await _tap(IN.MELEE)
	await _frames(2)
	Input.action_press(IN.QUICK_BOOST)
	await _frames(1)
	var early: StringName = gv3.state_machine.current_name()
	Input.action_release(IN.QUICK_BOOST)
	await _seconds(0.12)
	await _tap(IN.QUICK_BOOST)
	await _frames(2)
	var late: StringName = gv3.state_machine.current_name()
	_check("Cancelación controlada: el boost no corta la preparación pero sí tras la ventana",
		early == &"MeleeAttack" and late == &"QuickBoost", "pulsado al inicio → %s · tras la ventana → %s" % [early, late])
	await _seconds(0.5)

# --- E13 · Ritmo de combate ---
## Dispara el cañón y hace un dash. Devuelve [recarga restante / total, energía gastada].
func _e13_cannon_dash(dash: bool, energy: float) -> Array:
	await _reset_gv3()
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	w.heat = 0.0
	w.overheated = false
	w._secondary_cd = 0.0
	Input.action_press(IN.FIRE_SECONDARY)
	for i: int in 60:
		await _frames(1)
		if w._secondary_cd > 0.0:
			break
	Input.action_release(IN.FIRE_SECONDARY)
	gv3.energy = energy
	await _frames(3)
	if dash:
		await _tap(IN.QUICK_BOOST)
	else:
		await _frames(2)
	var out: Array = [w._secondary_cd / (w.secondary_cooldown * w.secondary_cooldown_mult), energy - gv3.energy]
	await _seconds(0.6)
	return out

func _test_e13_shot_cancel() -> void:
	var plain: Array = await _e13_cannon_dash(false, 100.0)
	var cut: Array = await _e13_cannon_dash(true, 100.0)
	var poor: Array = await _e13_cannon_dash(true, gv3.boost_energy_cost + 2.0)
	var m0: float = gv3.mass
	gv3.mass = 2.0
	var heavy: Array = await _e13_cannon_dash(true, 100.0)
	gv3.mass = m0
	var cost: float = gv3.boost_energy_cost + gv3.cancel_energy_cost
	_check("E13: el dash tras el cañón corta la recarga, cuesta energía y rinde menos en el pesado",
		plain[0] > 0.85 and cut[0] < 0.4 and absf(cut[1] - cost) < 0.5 and poor[0] > 0.8 and heavy[0] > cut[0] + 0.1 and heavy[0] < 0.65,
		"recarga sin dash %.2f · con dash %.2f (energía %.0f) · sin reserva %.2f · masa 2: %.2f" % [plain[0], cut[0], cut[1], poor[0], heavy[0]])

## Cuadros desde el golpe hasta el dash con la tecla repetida, y energía gastada.
func _e13_swing_dash(energy: float) -> Array:
	await _reset_gv3()
	gv3.energy = energy
	gv3._regen_block = 2.0   # sin recarga durante la medida
	await _tap(IN.MELEE)
	var n: int = 0
	while n < 90 and gv3.state_machine.current_name() != &"QuickBoost":
		gv3.buffer_input(IN.QUICK_BOOST)
		await _frames(1)
		n += 1
	gv3.clear_input_buffer()
	var spent: float = energy - gv3.energy
	await _seconds(0.6)
	return [n, spent]

func _test_e13_melee_cancel() -> void:
	var m0: float = gv3.mass
	gv3.mass = 0.8
	var light: Array = await _e13_swing_dash(100.0)
	gv3.mass = 2.0
	var heavy: Array = await _e13_swing_dash(100.0)
	gv3.mass = 0.8
	var poor: Array = await _e13_swing_dash(gv3.boost_energy_cost + 2.0)
	gv3.mass = m0
	var cost: float = gv3.boost_energy_cost + gv3.cancel_energy_cost
	_check("E13: cortar la espada cuesta energía, el pesado tarda más y sin reserva se espera al final del golpe",
		light[0] < heavy[0] and heavy[0] < 90 and absf(light[1] - cost) < 0.5 and poor[0] > light[0] and poor[0] < 90 and poor[1] < cost - 5.0,
		"ligero %d cuadros (energía %.0f) · pesado %d · sin reserva %d (energía %.0f)" % [light[0], light[1], heavy[0], poor[0], poor[1]])

## Cae desde 8 m con la energía dada. Devuelve [aterrizaje pesado (s), avanza (m/s), energía a los 0,3 s].
func _e13_drop(energy: float) -> Array:
	await _reset_gv3(Vector3(-80.0, 8.0, 95.0))
	for i: int in 120:
		if gv3.is_on_floor():
			break
		gv3.energy = energy
		gv3._regen_block = gv3.energy_regen_delay
		await _frames(1)
	var lag: float = gv3.landing_lag
	Input.action_press(IN.MOVE_FORWARD)
	await _tap(IN.QUICK_BOOST)
	var dashed: bool = gv3.state_machine.current_name() == &"QuickBoost"
	await _frames(16)
	var out: Array = [lag, gv3.horizontal_speed(), gv3.energy, dashed]
	await _seconds(0.7)
	out.append(gv3.landing_lag)
	out.append(gv3.horizontal_speed())
	Input.action_release(IN.MOVE_FORWARD)
	return out

func _test_e13_landing() -> void:
	var clean: Array = await _e13_drop(60.0)
	var empty: Array = await _e13_drop(2.0)
	await _seconds(0.5)
	_check("E13: caer con reserva deja actuar al instante; caer sin energía clava al robot y luego lo suelta",
		clean[0] == 0.0 and clean[3] and empty[0] > 0.3 and not empty[3] and empty[1] < gv3.walk_speed * 0.4
			and empty[4] == 0.0 and empty[5] > gv3.walk_speed * 0.4,
		"con reserva: pesado %.2f s, dash %s · agotado: %.2f s, dash %s, %.1f m/s y después %.1f m/s" % [clean[0], clean[3], empty[0], empty[3], empty[1], empty[5]])

func _chassis(id: String) -> ChassisData:
	return load("res://data/chassis/%s.tres" % id) as ChassisData

func _test_chassis_switch() -> void:
	await _reset_gv3()
	var res: Array[String] = []
	var ok: bool = true
	for id: String in ["sr5", "titan_v", "titan01", "ignis01", "gv3"]:
		var c := _chassis(id)
		gv3.apply_chassis(c)
		await _frames(5)
		var shape := gv3.collision_shape.shape as CapsuleShape3D
		var pivots_ok: bool = gv3.get_pivot(&"Spine") != null and gv3.get_pivot(&"Elbow_L") != null
		var muzzles_ok: bool = (gv3.get_node("WeaponSystem") as WeaponSystem)._muzzles.has(&"Muzzle_Primary")
		var blade_ok: bool = _melee().data == c.melee
		var expected_speed: float = float(c.stats.get("walk_speed", 17.0))
		var line_ok: bool = pivots_ok and muzzles_ok and blade_ok and is_equal_approx(gv3.walk_speed, expected_speed) \
			and is_equal_approx(shape.height, c.height) and gv3.can_transform == c.can_transform
		ok = ok and line_ok
		res.append("%s %s v%.0f h%.1f%s" % [c.display_name, "✓" if line_ok else "✗", gv3.walk_speed, shape.height, " transf." if c.can_transform else ""])
	await _tap(IN.TRANSFORM)
	await _seconds(0.5)
	_check("Chasis: los 5 se aplican (stats, colisión, pivotes, armas, espada)", ok and gv3.mode == MechaController.Mode.JET,
		" · ".join(res))
	await _reset_gv3()

func _test_specials() -> void:
	var lines: Array[String] = []
	var all_ok: bool = true
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01"]:
		await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
		gv3.apply_chassis(_chassis(id))
		gv3.energy = gv3.max_energy
		await _frames(5)
		var dist: float = 60.0 if id == "titan_v" else 9.0
		var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 95.0 - dist))
		e.health = e.max_health
		e.max_health = 5000.0
		e.health = 5000.0
		await _frames(5)
		var hp0: float = e.health
		var extra: String = ""
		var ok: bool = true
		if id == "sr5":
			var fake := Projectile.fire(e, gv3.global_position + Vector3(6, 4, 0), Vector3.LEFT, 1.0, {"mask": CollisionLayers.ENEMY_PROJECTILE_MASK, "lifetime": 10.0})
			await _tap(IN.SPECIAL)
			await _seconds(0.6)
			ok = not is_instance_valid(fake)
			extra = "borra proyectiles: %s" % ok
		elif id == "gv3" or id == "ignis01":
			await _tap(IN.SPECIAL)
			await _seconds(0.15)
			var inv: bool = gv3.invulnerable_time > 0.0
			await _seconds(0.8)
			ok = inv
			extra = "invulnerable: %s" % inv
		elif id == "titan01":
			await _tap(IN.SPECIAL)
			await _seconds(0.3)
			var front: bool = gv3.frontal_invulnerable_deg > 0.0
			# Esperar a que termine el tajo (los hit-stops lo alargan en tiempo real).
			for f: int in 300:
				if gv3.state_machine.current_name() != &"MeleeAttack":
					break
				await _frames(1)
			await _frames(5)
			var hot: bool = _melee().overheated > 0.0 and gv3.damage_taken_multiplier > 1.0
			ok = front and hot
			extra = "frente invulnerable: %s · sobrecalentado: %s · estado %s t=%.2f · vivo %s hp %d · proc %s" % [front, hot, gv3.state_machine.current_name(), gv3.state_machine.current.time_in_state, gv3.alive, int(gv3.health), gv3.is_physics_processing()]
		else:
			await _tap(IN.SPECIAL)
			await _seconds(1.5)
			extra = "a %d m" % int(dist)
		var dmg: float = hp0 - e.health
		ok = ok and dmg > 50.0
		all_ok = all_ok and ok
		lines.append("%s %s %d de daño (%s)" % [_melee().data.special_name, "✓" if ok else "✗", int(dmg), extra])
		_park(e)
		e.max_health = 700.0
	_check("Especiales de los 5 chasis", all_ok, " · ".join(lines))
	gv3.apply_chassis(_chassis("gv3"))

func _test_upgrades() -> void:
	await _reset_gv3()
	var up := gv3.get_node("Upgrades") as UpgradeManager
	var hp_before: float = gv3.max_health
	var armor_up: UpgradeData = load("res://data/upgrades/armor_plating.tres")
	var rate_up: UpgradeData = load("res://data/upgrades/fire_rate.tres")
	up.apply(armor_up)
	up.apply(rate_up)
	gv3.recompute_stats()
	gv3.recompute_stats()
	var hp_after: float = gv3.max_health
	var rate: float = (gv3.get_node("WeaponSystem") as WeaponSystem).primary_rate_mult
	gv3.apply_chassis(_chassis("titan01"))
	await _frames(3)
	var t1_hp: float = gv3.max_health
	var roll: Array = up.roll(3)
	_check("Mejoras: se aplican, no se acumulan al recalcular y se conservan al cambiar de chasis",
		is_equal_approx(hp_after, hp_before * 1.15) and is_equal_approx(rate, 1.12) and is_equal_approx(t1_hp, 2000.0 * 1.15) and roll.size() == 3,
		"blindaje %d → %d · cadencia ×%.2f · TITÁN-01 %d · sorteo %d cartas" % [int(hp_before), int(hp_after), rate, int(t1_hp), roll.size()])
	up.set_levels({})
	gv3.apply_chassis(_chassis("gv3"))

func _spawn_zombie(id: String, pos: Vector3) -> Zombie:
	var z := Zombie.create(load("res://data/zombies/%s.tres" % id))
	main.add_child(z)
	await _frames(1)
	z.activate(pos)
	return z

func _test_zombie_roles() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	var hp0: float = gv3.health
	var runner: Zombie = await _spawn_zombie("runner", Vector3(-80.0, 0.0, 70.0))
	await _seconds(2.5)
	var runner_hit: bool = gv3.health < hp0
	runner.take_damage(500.0, runner.get_aim_point(), Vector3.ZERO, false, gv3.global_position)
	# Blindado: el disparo frontal rebota en las placas; la espada las rompe.
	var brute: Zombie = await _spawn_zombie("brute", Vector3(-80.0, 0.0, 75.0))
	brute.rotation.y = 0.0
	brute.look_at(Vector3(-80.0, 0.0, 95.0) * Vector3(1, 0, 1) + Vector3(0, brute.global_position.y, 0), Vector3.UP)
	await _frames(2)
	var b0: float = brute.health
	brute.take_damage(100.0, brute.get_aim_point(), Vector3.ZERO, false, gv3.global_position, 1.0)
	var gun_dmg: float = b0 - brute.health
	var b1: float = brute.health
	for i: int in 4:
		brute.take_damage(100.0, brute.get_aim_point(), Vector3.ZERO, true, gv3.global_position, 2.2)
	var plates_broken: bool = brute.plates <= 0.0
	brute.take_damage(1e6, brute.get_aim_point(), Vector3.ZERO, true, gv3.global_position)
	# Escupidor: dispara en arco a distancia.
	var spitter: Zombie = await _spawn_zombie("spitter", Vector3(-80.0, 0.0, 40.0))
	var hp1: float = gv3.health
	var spit_ok: bool = false
	for f: int in 420:  # hasta 7 s: enfriamiento aleatorio + preparación + vuelo del ácido
		await _frames(1)
		if not get_tree().get_nodes_in_group(&"enemy_projectiles").is_empty() or gv3.health < hp1:
			spit_ok = true
			break
	spitter.take_damage(1e6, spitter.get_aim_point(), Vector3.ZERO, false, gv3.global_position)
	_check("Zombis: enjambre ataca, placas del blindado reducen disparos y ceden a la espada, escupidor lanza ácido",
		runner_hit and gun_dmg <= 25.0 and plates_broken and spit_ok,
		"enjambre dañó: %s · disparo frontal al blindado: %d de 100 · placas rotas con espada: %s · ácido: %s" % [runner_hit, int(gun_dmg), plates_broken, spit_ok])
	for z: Zombie in [runner, brute, spitter]:
		z.queue_free()
	gv3.recompute_stats()

func _test_wave_and_upgrade_flow() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 0.0))
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	var d := main.get_node("WaveDirector") as WaveDirector
	var offered: Array = [false]
	var cb := func(_i: int, _c: Array) -> void: offered[0] = true
	d.upgrade_offered.connect(cb)
	d.first_delay = 0.2
	d.start()
	await _seconds(1.5)
	var w: int = d.wave
	await _seconds(2.0)
	var alive: int = d.alive_count()
	# Limpiar la oleada a la fuerza (todos los zombis activos mueren).
	for k: int in 40:
		for n: Node in get_tree().get_nodes_in_group(&"enemies"):
			if n is Zombie:
				(n as Zombie).take_damage(1e6, (n as Zombie).get_aim_point(), Vector3.ZERO, false, gv3.global_position)
		await _seconds(0.25)
		if d.phase == WaveDirector.Phase.INTERMISSION:
			break
	var cleared: bool = d.phase == WaveDirector.Phase.INTERMISSION
	var hp_before: float = gv3.max_health
	var picked: bool = d.choose_upgrade(0, 0)
	d.upgrade_offered.disconnect(cb)
	_check("Oleadas: aparecen zombis, se limpia la oleada y se ofrece/aplica una mejora",
		w == 1 and alive > 0 and cleared and offered[0] and picked and d.kills > 0,
		"oleada %d · zombis activos %d · limpiada: %s · cartas: %s · elegida: %s · bajas %d" % [w, alive, cleared, offered[0], picked, d.kills])
	d.phase = WaveDirector.Phase.IDLE
	(gv3.get_node("Upgrades") as UpgradeManager).set_levels({})

func _test_stress() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 30.0))
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	var d := main.get_node("WaveDirector") as WaveDirector
	d.first_delay = 0.1
	d.start()
	var actions: Array[StringName] = [IN.MOVE_FORWARD, IN.MOVE_LEFT, IN.MOVE_RIGHT, IN.MOVE_BACK, IN.QUICK_BOOST, IN.TRANSFORM,
		IN.JUMP_ASCEND, IN.MELEE, IN.SPECIAL, IN.FIRE_PRIMARY, IN.FIRE_SECONDARY, IN.LOCK_ON, IN.DESCEND]
	var bad: int = 0
	var states_seen: Dictionary = {}
	var chassis_ids: Array[String] = ["gv3", "sr5", "titan_v", "titan01", "ignis01"]
	for i: int in 300:
		var a: StringName = actions[randi() % actions.size()]
		if randf() < 0.5:
			Input.action_press(a)
		else:
			Input.action_release(a)
		if i % 100 == 50:
			gv3.apply_chassis(_chassis(chassis_ids[(i / 100) % chassis_ids.size()]))
		await _frames(3)
		states_seen[gv3.state_machine.current_name()] = true
		if not gv3.velocity.is_finite() or not gv3.global_position.is_finite():
			bad += 1
	_release_all()
	d.phase = WaveDirector.Phase.IDLE
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		if n is Zombie:
			(n as Zombie).deactivate()
	await _seconds(2.5)
	var loop_ok: bool = not gv3.is_loop_playing(&"SFX_ThrusterLoop") or gv3.mode == MechaController.Mode.JET
	var ts_ok: bool = is_equal_approx(Engine.time_scale, 1.0)
	_check("Estrés: 15 s de entradas aleatorias con horda y cambios de chasis",
		bad == 0 and loop_ok and ts_ok and states_seen.size() >= 5,
		"valores inválidos %d · estados visitados %d · bucle del propulsor correcto: %s · time_scale 1: %s" % [bad, states_seen.size(), loop_ok, ts_ok])
	gv3.apply_chassis(_chassis("gv3"))

func _park(e: Node3D) -> void:
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.global_position += Vector3(0.0, -500.0, 0.0)

## En modo headless Godot no enruta eventos táctiles por el viewport, así que
## la prueba entrega cada evento directamente a TouchControls._input().
func _touch(idx: int, pos: Vector2, pressed: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = idx
	t.position = pos
	t.pressed = pressed
	(main.get_node("TouchControls") as TouchControls)._input(t)

func _drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var d := InputEventScreenDrag.new()
	d.index = idx
	d.position = pos
	d.relative = rel
	(main.get_node("TouchControls") as TouchControls)._input(d)

func _test_touch_controls() -> void:
	await _reset_gv3()
	var tc := main.get_node("TouchControls") as TouchControls
	tc.force_enabled = true
	tc.enabled = true
	tc.visible = true
	var hud0 := main.get_node("HUD") as HUD
	if hud0.is_picker_open():
		hud0._close_picker()
	var size: Vector2 = get_viewport().get_visible_rect().size
	# Joystick: dedo en la izquierda y arrastre hacia arriba = avanzar
	var start: Vector3 = gv3.global_position
	var o := Vector2(size.x * 0.15, size.y * 0.7)
	_touch(0, o, true)
	_drag(0, o + Vector2(0, -150), Vector2(0, -150))
	await _seconds(1.0)
	var moved: float = start.distance_to(gv3.global_position)
	# Mirar: segundo dedo en la derecha (zona libre) y arrastre horizontal
	var yaw0: float = gv3.camera_rig.yaw
	var lp := Vector2(size.x * 0.6, size.y * 0.25)
	_touch(1, lp, true)
	_drag(1, lp + Vector2(120, 0), Vector2(120, 0))
	await _frames(3)
	var turned: bool = absf(gv3.camera_rig.yaw - yaw0) > 0.3
	_touch(1, lp + Vector2(120, 0), false)
	_touch(0, o + Vector2(0, -150), false)
	await _seconds(0.5)
	# Botón ESPADA con un tercer dedo
	tc._layout()
	gv3.loadout.set_loadout(Loadout.Set.BLADE)   # E19: el golpe es del equipo de espada
	await _frames(2)
	var melee_pos: Vector2 = Vector2.ZERO
	for b: Dictionary in tc._buttons:
		if b.id == &"melee":
			melee_pos = b.pos
	_touch(2, melee_pos, true)
	await _frames(3)
	var st: StringName = gv3.state_machine.current_name()
	_touch(2, melee_pos, false)
	await _seconds(0.8)
	# Tocar una carta del hangar elige ese mecha
	var hud := main.get_node("HUD") as HUD
	hud._open_hangar()
	await _frames(3)
	var card := hud._picker_cards.get_child(1) as Control
	_touch(3, card.get_global_rect().get_center(), true)
	await _frames(2)
	_touch(3, card.get_global_rect().get_center(), false)
	await _frames(3)
	var picked: bool = gv3.chassis.id == &"sr5" and not hud.is_picker_open()
	_check("Controles táctiles: joystick, mirar, botón de espada y tocar cartas",
		moved > 6.0 and turned and st == &"MeleeAttack" and picked,
		"avanzó %.1f m · giró cámara: %s · ESPADA → %s · carta tocada → %s" % [moved, turned, st, gv3.chassis.display_name])
	tc.force_enabled = false
	tc.enabled = false
	gv3.apply_chassis(_chassis("gv3"))
	var d := main.get_node("WaveDirector") as WaveDirector
	d.phase = WaveDirector.Phase.IDLE

# =====================================================================
# v3 · Combate estilo Gundam Breaker 4, piezas y Full Burst
# =====================================================================
## Pesado neutro, lanzador (tras L1) y remate (tras L3) sobre un blanco fijo.
func _test_heavy_tree() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 86.0))
	e.health = e.max_health
	var labels: Array[String] = []
	var cb := func(_t: Node3D, _d: float, _b: bool) -> void:
		if labels.is_empty() or labels[-1] != _melee().last_label:
			labels.append(_melee().last_label)
	_melee().hit_landed.connect(cb)
	# Pesado neutro
	await _tap(IN.HEAVY)
	await _seconds(0.9)
	var neutral: String = _melee().last_label
	# L1 → pesado = lanzador (el mecha sube)
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	await _tap(IN.MELEE)
	await _seconds(0.12)
	await _tap(IN.HEAVY)
	var max_y: float = 0.0
	for f: int in 50:
		await _frames(1)
		max_y = maxf(max_y, gv3.global_position.y)
	var launcher: String = _melee().last_label
	await _seconds(1.5)
	# L1 L2 L3 → pesado = remate
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	for k: int in 3:
		await _tap(IN.MELEE)
		await _seconds(0.2)
	await _tap(IN.HEAVY)
	await _seconds(1.0)
	var finisher: String = _melee().last_label
	_melee().hit_landed.disconnect(cb)
	_check("GB4: pesado neutro, lanzador tras L1 (eleva al mecha) y remate tras L3",
		neutral == "heavy" and launcher == "launcher" and max_y > 3.0 and finisher == "finisher",
		"neutro %s · tras L1 %s (altura %.1f m) · tras L3 %s · golpes %s" % [neutral, launcher, max_y, finisher, labels])
	_park(e)

## Mantener pesado: nivel 2 de carga, golpe cargado con más daño que el pesado normal.
func _test_charged_heavy() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 86.0))
	e.health = e.max_health
	var max_level: Array[int] = [0]
	var cb := func(_r: float, l: int) -> void: max_level[0] = maxi(max_level[0], l)
	_melee().charge_changed.connect(cb)
	var hp0: float = e.health
	_arm_for(IN.HEAVY)
	Input.action_press(IN.HEAVY)
	await _seconds(1.15)
	var state_while: StringName = gv3.state_machine.current_name()
	Input.action_release(IN.HEAVY)
	await _seconds(1.0)
	var charged_dmg: float = hp0 - e.health
	var label: String = _melee().last_label
	_melee().charge_changed.disconnect(cb)
	# Referencia: pesado sin cargar (el cargado empujó al blanco: se recoloca)
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	e = _activate("Enemy_Static", Vector3(-80.0, 0.0, 86.0))
	e.health = e.max_health
	await _frames(5)
	var hp1: float = e.health
	await _tap(IN.HEAVY)
	await _seconds(1.0)
	var heavy_dmg: float = hp1 - e.health
	_check("GB4: golpe pesado cargado (nivel 2) hace más daño que el pesado normal",
		state_while == &"MeleeAttack" and max_level[0] == 2 and label == "charged" and charged_dmg > heavy_dmg * 1.5 and heavy_dmg > 0.0,
		"nivel máx %d · tipo %s · daño cargado %d vs pesado %d" % [max_level[0], label, int(charged_dmg), int(heavy_dmg)])
	_park(e)

## En el aire: ligero = combo aéreo (queda suspendido); pesado = picado con explosión.
func _test_aerial_and_plunge() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 95.0))
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	var z: Zombie = await _spawn_zombie("runner", Vector3(20.0, 0.0, 88.0))
	z.health = 5000.0
	z.process_mode = Node.PROCESS_MODE_DISABLED  # quieto como blanco
	await _tap(IN.JUMP_ASCEND)
	await _seconds(0.25)
	await _tap(IN.MELEE)
	await _frames(3)
	var aerial: String = _melee().last_label
	await _seconds(0.25)
	var still_air: bool = not gv3.is_on_floor() and gv3.global_position.y > 2.0
	await _tap(IN.HEAVY)
	await _frames(3)
	var plunge: String = _melee().last_label
	var hp0: float = z.health
	z.process_mode = Node.PROCESS_MODE_INHERIT
	var landed: bool = false
	for f: int in 120:
		await _frames(1)
		if gv3.is_on_floor():
			landed = true
			break
	await _seconds(0.4)
	var aoe_dmg: float = hp0 - z.health
	_check("GB4: combo aéreo suspendido y picado con explosión al aterrizar",
		aerial == "aerial" and still_air and plunge == "plunge" and landed and aoe_dmg > 0.0,
		"aéreo %s · en el aire: %s · picado %s · aterrizó %s · daño en área %d" % [aerial, still_air, plunge, landed, int(aoe_dmg)])
	z.queue_free()
	gv3.recompute_stats()

## Malabares (lanzador deja al zombi en el aire) y ruptura con botín.
func _test_juggle_and_break() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	for p: Node in get_tree().get_nodes_in_group(&"pickups"):
		p.queue_free()
	var runner: Zombie = await _spawn_zombie("runner", Vector3(-80.0, 0.0, 60.0))
	runner.health = 5000.0
	await _frames(5)
	runner.take_damage(10.0, runner.get_aim_point(), Vector3(0.0, 19.0, 0.0), true, gv3.global_position, 2.0, 0.0)
	var airborne: bool = runner.state == Zombie.Z.AIRBORNE
	var max_y: float = 0.0
	for f: int in 40:
		await _frames(1)
		max_y = maxf(max_y, runner.global_position.y)
	var brute: Zombie = await _spawn_zombie("brute", Vector3(-60.0, 0.0, 60.0))
	var near: Zombie = await _spawn_zombie("runner", Vector3(-62.0, 0.0, 64.0))
	near.health = 5000.0
	await _frames(3)
	var near_hp: float = near.health
	var broke: Array[bool] = [false]
	brute.broken.connect(func(_z: Zombie) -> void: broke[0] = true)
	brute.take_damage(50.0, brute.get_aim_point(), Vector3.ZERO, true, Vector3(-60.0, 0.0, 30.0), 2.2, 600.0)
	await _frames(2)
	var stunned: bool = brute.state == Zombie.Z.STAGGER and brute.is_broken()
	var b_hp: float = brute.health
	brute.take_damage(100.0, brute.get_aim_point(), Vector3.ZERO, false, Vector3(-60.0, 0.0, 30.0), 1.0)
	var amplified: float = b_hp - brute.health
	var loot: int = get_tree().get_nodes_in_group(&"pickups").size()
	_check("Ruptura: lanzador deja al zombi en el aire; BREAK aturde, ×2 daño, explota sobre otros zombis y suelta botín",
		airborne and max_y > 2.0 and max_y < 3.4 and broke[0] and stunned and amplified >= 190.0 and near.health < near_hp and loot > 0,
		"en el aire %s (%.1f m) · break %s · aturdido %s · daño ×%.1f · vecino dañado %s · botín %d" % [airborne, max_y, broke[0], stunned, amplified / 100.0, near.health < near_hp, loot])
	for z: Zombie in [runner, brute, near]:
		z.queue_free()
	for p: Node in get_tree().get_nodes_in_group(&"pickups"):
		p.queue_free()

## Piezas: equipar suma estadísticas, misiles simultáneos, reciclado y recogida con imán.
func _test_parts_build() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var build := gv3.get_node("Build") as BuildManager
	# Punto de partida limpio: el botín aleatorio de pruebas anteriores (rupturas)
	# pudo equipar piezas y dejar recogibles en el suelo.
	for p: Node in get_tree().get_nodes_in_group(&"pickups"):
		p.queue_free()
	for slot: int in PartData.Slot.size():
		build.unequip(slot as PartData.Slot)
	await _frames(2)
	var weapons := gv3.get_node("WeaponSystem") as WeaponSystem
	var hp0: float = gv3.max_health
	var torso := load("res://data/parts/torso_reinforced.tres") as PartData
	var missiles := load("res://data/parts/pack_missiles.tres") as PartData
	var thruster := load("res://data/parts/pack_thruster.tres") as PartData
	build.offer(torso)
	var hp_ok: bool = absf(gv3.max_health - hp0 * 1.12) < 1.0
	build.offer(missiles)
	var missiles_ok: bool = weapons.missile_count == 4
	gv3.burst = 0.0
	var salvaged: bool = not build.offer(thruster)  # común en ranura con rara → reciclada
	var burst_gain: bool = gv3.burst > 0.0
	# Las mejoras de oleada y las piezas conviven sin acumularse
	var ups := gv3.get_node("Upgrades") as UpgradeManager
	ups.set_levels({&"armor_plating": 1})
	# StatBlock suma los porcentajes (+15 % mejora, +12 % pieza = ×1,27): sin efecto bola de nieve.
	var combined_ok: bool = absf(gv3.max_health - hp0 * 1.27) < 2.0
	ups.set_levels({})
	var after_reset: bool = absf(gv3.max_health - hp0 * 1.12) < 1.0
	# Disparo de cañón con misiles de mochila (armas simultáneas)
	weapons._secondary_cd = 0.0
	weapons.heat = 0.0
	weapons.overheated = false
	Input.action_press(IN.FIRE_SECONDARY)
	await _frames(30)   # E9: el tiro sale cuando el brazo termina de subir
	Input.action_release(IN.FIRE_SECONDARY)
	var heat_from_missiles: bool = weapons.heat > 0.0
	# Recogida con imán
	var arms := load("res://data/parts/arms_power.tres") as PartData
	PartPickup.spawn(gv3.global_position + Vector3(10.0, 0.0, 0.0), PartPickup.Kind.PART, arms)
	await _seconds(1.8)
	var picked: bool = build.part_in(PartData.Slot.ARMS) == arms
	var arms_slot: String = String(build.part_in(PartData.Slot.ARMS).id) if build.part_in(PartData.Slot.ARMS) != null else "vacía"
	var attach: bool = build.get_node_or_null("PartAttachments") != null
	for slot: PartData.Slot in [PartData.Slot.TORSO, PartData.Slot.BACKPACK, PartData.Slot.ARMS]:
		build.unequip(slot)
	var clean: bool = absf(gv3.max_health - hp0) < 1.0 and weapons.missile_count == 0
	_check("Piezas: estadísticas, misiles simultáneos, reciclado, convivencia con mejoras e imán de recogida",
		hp_ok and missiles_ok and salvaged and burst_gain and combined_ok and after_reset and heat_from_missiles and picked and attach and clean,
		"blindaje ×1.12 %s · misiles %s · reciclada %s (+burst %s) · mejora+pieza %s · reset %s · calor misiles %s · recogida %s (%s) · accesorio %s · limpio %s" % [
			hp_ok, missiles_ok, salvaged, burst_gain, combined_ok, after_reset, heat_from_missiles, picked, arms_slot, attach, clean])
	await _seconds(1.0)

## Full Burst: barra llena → secuencia invulnerable con misiles teledirigidos y onda final.
func _test_full_burst() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 0.0))
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	var zs: Array[Zombie] = []
	for k: int in 5:
		var a: float = TAU * k / 5.0
		var z: Zombie = await _spawn_zombie("runner", Vector3(cos(a) * 30.0, 0.0, sin(a) * 30.0))
		z.health = 260.0
		zs.append(z)
	await _frames(3)
	var blocked: bool = not gv3.can_full_burst()
	gv3.burst = gv3.burst_max
	await _tap(IN.BURST)
	await _frames(3)
	var in_burst: bool = gv3.state_machine.current_name() == &"FullBurst"
	var consumed: bool = gv3.burst == 0.0
	var hp_before: float = gv3.health
	gv3.take_damage(500.0, gv3.global_position, Vector3.ZERO, true, gv3.global_position + Vector3(10, 0, 0))
	var invulnerable: bool = gv3.health == hp_before
	var max_y: float = 0.0
	for f: int in 360:  # los hit-stops alargan la secuencia en ticks de física
		await _frames(1)
		max_y = maxf(max_y, gv3.global_position.y)
		if f > 60 and gv3.state_machine.current_name() != &"FullBurst":
			break
	var damaged: int = 0
	for z: Zombie in zs:
		if not z.active or z.health < 260.0:
			damaged += 1
	var ended: bool = gv3.state_machine.current_name() != &"FullBurst"
	_check("Full Burst: requiere barra llena, invulnerable, se eleva, misiles teledirigidos y onda final",
		blocked and in_burst and invulnerable and max_y > 4.0 and damaged >= 4 and ended and consumed,
		"bloqueado sin barra %s · estado %s · invulnerable %s · altura %.1f m · zombis alcanzados %d/5 · terminó %s" % [
			blocked, in_burst, invulnerable, max_y, damaged, ended])
	for z: Zombie in zs:
		z.queue_free()
	await _seconds(0.6)
	gv3.recompute_stats()

# =====================================================================
# v3.1 · Transformación en vehículo y habilidad de vehículo de los 4 chasis
# =====================================================================
func _test_all_vehicles() -> void:
	var lines: Array[String] = []
	var all_ok: bool = true
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01"]:
		await _reset_gv3(Vector3(20.0, 0.0, 100.0))
		gv3.apply_chassis(_chassis(id))
		gv3.max_health = 99999.0
		gv3.health = 99999.0
		await _frames(5)
		await _tap(IN.TRANSFORM)
		await _seconds(gv3.transform_duration + 0.15)
		var vehicle_ok: bool = gv3.mode == MechaController.Mode.JET
		var st: StringName = gv3.state_machine.current_name()
		var expect: StringName = &"FlightMode" if gv3.vehicle_flies() else &"VehicleMode"
		# Conducir/volar hacia delante (−Z, lejos de las coberturas)
		Input.action_press(IN.MOVE_FORWARD)
		await _seconds(1.6)
		var speed: float = gv3.horizontal_speed()
		Input.action_release(IN.MOVE_FORWARD)
		# Habilidad del vehículo contra un zombi delante
		var fwd := Vector3(-sin(gv3.facing_yaw), 0.0, -cos(gv3.facing_yaw))
		if gv3.vehicle_flies():
			fwd = gv3.camera_rig.get_aim_direction()
			fwd.y = 0.0
			fwd = fwd.normalized()
		var zpos: Vector3 = gv3.global_position + fwd * (30.0 if gv3.vehicle_flies() else 9.0)
		zpos.y = 0.0
		var z: Zombie = await _spawn_zombie("brute" if id == "titan01" else "runner", zpos)
		z.health = 5000.0
		z.process_mode = Node.PROCESS_MODE_DISABLED
		await _frames(2)
		z.process_mode = Node.PROCESS_MODE_INHERIT
		var hp0: float = z.health
		gv3.energy = gv3.max_energy
		var ab := gv3.get_node("VehicleAbility") as VehicleAbility
		if gv3.vehicle_flies():
			gv3.camera_rig.pitch = atan2((z.get_aim_point() - gv3.camera_rig.get_aim_origin()).y,
				Vector2(zpos.x - gv3.global_position.x, zpos.z - gv3.global_position.z).length())
			await _frames(2)
		await _tap(IN.SPECIAL)
		await _seconds(2.2)
		var used: bool = ab.cooldown > 0.0
		var dmg: float = hp0 - z.health
		z.queue_free()
		await _tap(IN.TRANSFORM)
		await _seconds(gv3.transform_duration + 0.2)
		var back: bool = gv3.mode == MechaController.Mode.ROBOT
		var min_speed: float = gv3.walk_speed * 1.6
		var ok: bool = vehicle_ok and st == expect and speed > min_speed and used and dmg > 0.0 and back
		all_ok = all_ok and ok
		lines.append("%s→%s %s (%s, %.0f m/s, %s %d dmg)" % [id, gv3.chassis.vehicle_name, "✓" if ok else "✗", st, speed, ab.display_name(), int(dmg)])
		await _seconds(0.5)
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(5)
	gv3.recompute_stats()
	_check("Vehículos: los 5 se transforman, se mueven más rápido que a pie, usan su habilidad y vuelven a robot",
		all_ok, " · ".join(lines))

## GV-3: robot → guardián (C) vuela bajo y puede usar la espada; Q vuelve a robot.
func _test_gv3_guardian() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	await _tap(IN.GUARDIAN)
	await _seconds(gv3.transform_duration + 0.15)
	var guardian: bool = gv3.mode == MechaController.Mode.GUARDIAN
	var st: StringName = gv3.state_machine.current_name()
	Input.action_press(IN.JUMP_ASCEND)
	await _seconds(0.8)
	Input.action_release(IN.JUMP_ASCEND)
	var alt: float = gv3.global_position.y
	await _seconds(1.0)
	var held: bool = absf(gv3.global_position.y - alt) < 1.5  # vuelo bajo estable al soltar
	await _tap(IN.MELEE)
	await _frames(3)
	var melee_ok: bool = gv3.state_machine.current_name() == &"MeleeAttack"
	await _seconds(1.0)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.2)
	var back: bool = gv3.mode == MechaController.Mode.ROBOT
	await _seconds(2.0)
	_check("GV-3 Guardián: vuela, usa la espada y vuelve a robot",
		guardian and st == &"FlightMode" and alt > 4.0 and held and melee_ok and back,
		"guardián %s · estado %s · altura %.1f m (mantiene %s) · espada %s · robot %s" % [guardian, st, alt, held, melee_ok, back])

# =====================================================================
# v3.2 · HUD: botín apilado, cadena BREAK junto al combo, ayuda contextual,
# fila R según la forma y tope de columnas de luz.
# =====================================================================
func _test_hud_readability() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	var hud := main.get_node("HUD") as HUD
	if hud.is_picker_open():
		hud._close_picker()
	var ids: Array[String] = ["arms_power", "legs_sprint", "ranged_rail", "pack_wings"]
	for id: String in ids:
		hud._on_part(load("res://data/parts/%s.tres" % id) as PartData, false)
	await _frames(3)
	var visible_feed: int = 0
	for f: Dictionary in hud._feed:
		if (f.panel as Panel).visible:
			visible_feed += 1
	var newest_top: bool = (hud._feed[0].title as Label).text.contains("Alas de enlace")
	GameFeelManager.report_break(gv3.global_position + Vector3(0, 0, -20), false)
	GameFeelManager.report_break(gv3.global_position + Vector3(0, 0, -22), false)
	await _frames(2)
	var chain_ok: bool = hud._break_label.text == "BREAK ×2" and not hud._banner.text.contains("BREAK")
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.2)
	await _frames(2)
	var hint_ok: bool = hud.command_panel.visible and not hud._hint_panel.visible \
		and hud.command_panel.row_text(&"transform").contains("Q") and hud.command_panel.row_text(&"transform").contains("robot") \
		and hud.command_panel.row_text(&"special").contains(gv3.chassis.vehicle_special_name)
	var special_ok: bool = hud._special_label.text.begins_with(gv3.chassis.vehicle_special_name.to_upper())
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.2)
	for p: Node in get_tree().get_nodes_in_group(&"pickups"):
		p.queue_free()
	await _frames(2)
	var rare := load("res://data/parts/arms_shield.tres") as PartData
	for k: int in 6:
		PartPickup.spawn(gv3.global_position + Vector3(60.0 + k * 3.0, 0.0, -60.0), PartPickup.Kind.PART, rare)
	await _frames(3)
	var pillars_ok: bool = PartPickup._pillars_alive <= PartPickup.MAX_PILLARS
	for p: Node in get_tree().get_nodes_in_group(&"pickups"):
		p.queue_free()
	await _frames(2)
	_check("HUD v3.2: botín apilado (3 máx.), BREAK ×N junto al combo sin cartel central, ayuda contextual, fila R por forma y tope de columnas",
		visible_feed == 3 and newest_top and chain_ok and hint_ok and special_ok and pillars_ok,
		"avisos %d (nuevo arriba %s) · cadena «%s» · ayuda %s «%s» · R «%s» · columnas %d" % [
			visible_feed, newest_top, hud._break_label.text, hud.command_panel.visible, hud.command_panel.row_text(&"transform"), hud._special_label.text, PartPickup._pillars_alive])

# =====================================================================
# v3.3 · Modelos .glb: piloto GV-3 (cabeza + mochila), sockets, materiales
# compartidos, culling, limpieza de física/luces, fallback y accesorio de pieza.
# =====================================================================
func _test_glb_models() -> void:
	var data: ChassisData = _chassis("gv3")
	var v: Node3D = ChassisBuilder.build_visual(data)
	var slots: PackedStringArray = v.get_meta(&"glb_slots", PackedStringArray())
	var neck := v.find_child("Neck", true, false) as Node3D
	var head_model := neck.get_node_or_null("Model_head") as Node3D
	var proc_left: int = 0
	for c: Node in neck.get_children():
		if c is MeshInstance3D:
			proc_left += 1
	var thr := v.find_child("ThrusterFX_L", true, false) as Node3D
	var socket_ok: bool = thr != null and thr.position.distance_to(Vector3(-0.6, -0.55, 1.3)) < 0.01 and thr.get_node_or_null("Flame") != null
	var shared_mat: bool = false
	var culled: bool = false
	if head_model != null:
		for mi: Node in head_model.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			culled = m.visibility_range_end == ModelLibrary.VIS_RANGE_ROBOT
			var sm := m.get_surface_override_material(0) as ShaderMaterial
			shared_mat = sm != null and sm.has_meta("role") and sm.shader.resource_path == ChassisBuilder.HULL_SHADER_PATH
	var has_head: bool = head_model != null
	var no_physics: bool = v.find_children("*", "CollisionObject3D", true, false).is_empty() \
		and v.find_children("*", "Light3D", true, false).is_empty()
	v.free()
	# Fallback procedural: interruptor global apagado y carpeta inexistente.
	ModelLibrary.enabled = false
	var v2: Node3D = ChassisBuilder.build_visual(data)
	var fb_off: bool = v2.find_child("Model_head", true, false) == null and v2.find_child("Visor", true, false) != null
	v2.free()
	ModelLibrary.enabled = true
	var ghost: ChassisData = data.duplicate() as ChassisData
	ghost.model_set = &"no_existe"
	var v3: Node3D = ChassisBuilder.build_visual(ghost)
	var fb_missing: bool = v3.find_child("Model_head", true, false) == null and v3.find_child("Visor", true, false) != null
	v3.free()
	# Limpieza de un .glb "sucio": cuerpo físico, forma y luz fuera; la malla se queda.
	var dirty := Node3D.new()
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	body.add_child(cs)
	var inner := MeshInstance3D.new()
	inner.mesh = BevelMesh.box(Vector3.ONE)
	body.add_child(inner)
	dirty.add_child(body)
	dirty.add_child(OmniLight3D.new())
	ModelLibrary.sanitize(dirty)
	var clean: bool = dirty.find_children("*", "CollisionObject3D", true, false).is_empty() \
		and dirty.find_children("*", "Light3D", true, false).is_empty() and dirty.find_children("*", "MeshInstance3D", true, false).size() == 1
	dirty.free()
	# En juego: el GV-3 de la escena usa los modelos y la pieza con .glb se acopla.
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var live: bool = gv3.visual.find_child("Model_head", true, false) != null
	var build := gv3.get_node("Build") as BuildManager
	build.offer(load("res://data/parts/arms_shield.tres") as PartData)
	await _frames(2)
	var part_glb: bool = gv3.visual.find_child("Model_part", true, false) != null
	build.unequip(PartData.Slot.ARMS)
	await _frames(2)
	_check("Modelos .glb: piloto GV-3 (cabeza+mochila), sockets, material compartido, culling, sin física/luces, fallback y pieza",
		slots.has("head") and slots.has("backpack") and has_head and proc_left == 0 and socket_ok and shared_mat
		and culled and no_physics and fb_off and fb_missing and clean and live and part_glb,
		"slots %s · mallas procedurales en Neck %d · socket llama %s · material compartido %s · culling %s · sin física/luces %s · fallback %s/%s · limpieza %s · en juego %s · pieza .glb %s" % [
			slots, proc_left, socket_ok, shared_mat, culled, no_physics, fb_off, fb_missing, clean, live, part_glb])

# =====================================================================
# v3.4 · Menú de pausa (Esc), ajustes persistentes, IGNIS-01 y fluidez de combos
# =====================================================================
func _test_pause_menu() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	var pm := main.get_node("PauseMenu") as PauseMenu
	var hud := main.get_node("HUD") as HUD
	if hud.is_picker_open():
		hud._close_picker()
	await _tap(IN.PAUSE)
	await _frames(2)
	var opened: bool = pm.is_open() and get_tree().paused
	# Con el árbol en pausa el mecha no se mueve aunque se pulse avanzar.
	var p0: Vector3 = gv3.global_position
	Input.action_press(IN.MOVE_FORWARD)
	await _frames(20)
	Input.action_release(IN.MOVE_FORWARD)
	var frozen: bool = gv3.global_position.distance_to(p0) < 0.01
	# Ajustes y vuelta atrás con Esc (Esc en una subpágina vuelve a la principal).
	pm._show_page("settings")
	await _tap(IN.PAUSE)
	await _frames(2)
	var back_to_main: bool = pm.is_open() and (pm._pages["main"] as Control).visible
	var web_quit_hidden: bool = pm._quit_btn.visible == (not OS.has_feature("web"))
	# Reiniciar oleada desde la pausa: retira la horda y reanuda.
	var d := main.get_node("WaveDirector") as WaveDirector
	d.first_delay = 0.1
	d.start()
	await _seconds(0.1)
	pm._refresh()
	var restart_enabled: bool = not pm._restart_btn.disabled
	await _tap(IN.PAUSE)  # cierra (estaba en la principal)
	await _frames(2)
	var closed: bool = not pm.is_open() and not get_tree().paused
	pm.open()
	pm.restart_wave()
	await _frames(2)
	var restarted: bool = not get_tree().paused and d.alive_count() == 0 and d.phase == WaveDirector.Phase.INTERMISSION
	d.phase = WaveDirector.Phase.IDLE
	_check("Pausa: Esc abre/cierra y congela el juego, Esc en Ajustes vuelve atrás, reiniciar oleada, Salir oculto en web",
		opened and frozen and back_to_main and web_quit_hidden and restart_enabled and closed and restarted,
		"abre %s · congela %s · atrás %s · salir ok %s · reinicio activo %s · cierra %s · reinicia %s" % [
			opened, frozen, back_to_main, web_quit_hidden, restart_enabled, closed, restarted])

func _test_settings_persist() -> void:
	var real_path: String = Settings.file_path
	var snapshot: Array = [Settings.render_scale, Settings.quality, Settings.glb_models, Settings.master_volume,
		Settings.sfx_volume, Settings.ambient_volume, Settings.mouse_sensitivity, Settings.show_hints, Settings.max_fps, Settings.invert_y]
	Settings.file_path = "user://settings_test.cfg"
	Settings.render_scale = 0.7
	Settings.quality = Settings.Quality.LOW
	Settings.glb_models = false
	Settings.master_volume = 0.5
	Settings.sfx_volume = 0.25
	Settings.ambient_volume = 0.0
	Settings.mouse_sensitivity = 1.8
	Settings.show_hints = false
	Settings.max_fps = 30
	Settings.invert_y = true
	Settings.apply()
	var saved: bool = Settings.save_settings() == OK
	var applied: bool = is_equal_approx(get_tree().root.scaling_3d_scale, 0.7) and not ModelLibrary.enabled \
		and absf(Settings.bus_volume(&"SFX") - 0.25) < 0.01 and Engine.max_fps == 30 \
		and absf(gv3.camera_rig.mouse_sensitivity - gv3.camera_rig._base_mouse_sens * 1.8) < 0.00001 and gv3.camera_rig.invert_y \
		and not (main.find_child("Sun", true, false) as DirectionalLight3D).shadow_enabled
	# Otra "sesión": valores distintos en memoria y se recargan del archivo.
	Settings.render_scale = 1.0
	Settings.quality = Settings.Quality.HIGH
	Settings.glb_models = true
	Settings.master_volume = 1.0
	Settings.mouse_sensitivity = 1.0
	var loaded: bool = Settings.load_settings() and is_equal_approx(Settings.render_scale, 0.7) \
		and Settings.quality == Settings.Quality.LOW and not Settings.glb_models and is_equal_approx(Settings.master_volume, 0.5) \
		and is_equal_approx(Settings.mouse_sensitivity, 1.8) and not Settings.show_hints and Settings.max_fps == 30
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings_test.cfg"))
	# Restaurar los ajustes reales.
	Settings.file_path = real_path
	Settings.render_scale = snapshot[0]
	Settings.quality = snapshot[1]
	Settings.glb_models = snapshot[2]
	Settings.master_volume = snapshot[3]
	Settings.sfx_volume = snapshot[4]
	Settings.ambient_volume = snapshot[5]
	Settings.mouse_sensitivity = snapshot[6]
	Settings.show_hints = snapshot[7]
	Settings.max_fps = snapshot[8]
	Settings.invert_y = snapshot[9]
	Settings.apply()
	_check("Ajustes: se aplican al instante (escala 3D, calidad/sombras, .glb, buses de audio, FPS, sensibilidad) y persisten en settings.cfg",
		saved and applied and loaded, "guardado %s · aplicado %s · recargado %s" % [saved, applied, loaded])

## IGNIS-01: combo de 5 golpes rápidos, uppercut final que lanza y Erupción ígnea.
func _test_ignis_fighter() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	gv3.apply_chassis(_chassis("ignis01"))
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	await _frames(5)
	var fists: bool = _melee().data.archetype == MeleeData.Archetype.FISTS and _melee().data.combo.size() == 5
	var flames: bool = gv3.visual.find_child("Vane_0", true, false) != null
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 87.0))
	e.max_health = 9000.0
	e.health = 9000.0
	var hits: Array[int] = [0]
	var cb := func(_t: Node3D, _d: float, _b: bool) -> void: hits[0] += 1
	_melee().hit_landed.connect(cb)
	var t0: int = Time.get_ticks_msec()
	for k: int in 5:
		await _tap(IN.MELEE)
		await _seconds(0.14)
	await _seconds(0.5)
	var combo_ms: int = Time.get_ticks_msec() - t0
	var last_label: String = _melee().last_label
	_melee().hit_landed.disconnect(cb)
	_park(e)
	# Erupción contra zombis: explosión que los eleva.
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	gv3.energy = gv3.max_energy
	var zs: Array[Zombie] = []
	for k: int in 3:
		var z: Zombie = await _spawn_zombie("runner", Vector3(16.0 + k * 4.0, 0.0, 90.0))
		z.health = 3000.0
		zs.append(z)
	await _frames(3)
	await _tap(IN.SPECIAL)
	var launched: int = 0
	var damaged: int = 0
	for f: int in 90:
		await _frames(1)
		for z: Zombie in zs:
			if z.state == Zombie.Z.AIRBORNE:
				launched = maxi(launched, 1)
	for z: Zombie in zs:
		if z.health < 3000.0:
			damaged += 1
		z.queue_free()
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	gv3.recompute_stats()
	_check("IGNIS-01: puños ígneos, combo de 5 golpes y Erupción ígnea que daña y eleva a la horda",
		fists and flames and hits[0] >= 5 and last_label == "combo" and damaged >= 2 and launched > 0,
		"puños %s · halo de llamas %s · impactos %d en %d ms · Erupción: dañados %d/3, elevados %s" % [fists, flames, hits[0], combo_ms, damaged, launched > 0])

## Fluidez GB4: búfer largo (pulsar antes de tiempo cuenta), ligero tras pesado
## reinicia el combo sin esperar toda la recuperación y cancelación temprana al acertar.
func _test_combo_flow() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 86.0))
	e.max_health = 9000.0
	e.health = 9000.0
	await _frames(3)
	var buffer_ok: bool = gv3.LONG_BUFFER_TIME > gv3.input_buffer_time
	# Pesado y, durante su golpe, ligero: debe volver al combo (paso 0) antes de que acabe la recuperación.
	await _tap(IN.HEAVY)
	await _seconds(0.12)
	await _tap(IN.MELEE)
	var restarted: bool = false
	var heavy_total: float = _melee().data.heavy_step.total_time()
	var t: float = 0.0
	while t < heavy_total + 0.4:
		await _frames(1)
		t += 1.0 / 60.0
		if _melee().last_label == "combo":
			restarted = true
			break
	var early: bool = restarted and t < heavy_total + 0.05
	await _seconds(0.6)
	# Cancelación temprana a Quick Boost tras conectar.
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	e = _activate("Enemy_Static", Vector3(-80.0, 0.0, 86.0))
	e.health = e.max_health
	await _tap(IN.MELEE)
	var boosted: bool = false
	for f: int in 30:
		await _frames(1)
		if _melee().had_contact():
			await _tap(IN.QUICK_BOOST)
			# El hit-stop congela el tiempo de juego unos ticks: se espera a que corra.
			for g: int in 40:
				await _frames(1)
				if gv3.state_machine.current_name() == &"QuickBoost":
					boosted = true
					break
			break
	_park(e)
	await _seconds(0.6)
	_check("Combos GB4: búfer largo, ligero tras pesado reinicia el combo antes de tiempo y cancelación temprana al acertar",
		buffer_ok and restarted and early and boosted,
		"búfer %s · reinicio %s (a %.2f s de %.2f) · boost al acertar %s" % [buffer_ok, restarted, t, heavy_total, boosted])

# =====================================================================
# Vertical slice · Etapa 1 · Métricas de partida
# =====================================================================
func _test_match_stats() -> void:
	var st := main.get_node("MatchStats") as MatchStats
	var d := main.get_node("WaveDirector") as WaveDirector
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	st.reset()
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 86.0))
	e.max_health = 9000.0
	e.health = 9000.0
	d.wave_started.emit(1)                       # oleada abierta
	for k: int in 3:
		await _tap(IN.MELEE)
		await _seconds(0.2)
	await _seconds(0.4)
	await _tap(IN.HEAVY)
	await _seconds(0.9)
	gv3.loadout.set_loadout(Loadout.Set.GUNS)
	Input.action_press(IN.FIRE_PRIMARY)
	await _seconds(0.4)
	Input.action_release(IN.FIRE_PRIMARY)
	await _tap(IN.QUICK_BOOST)
	await _seconds(0.5)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.2)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.2)
	var z: Zombie = await _spawn_zombie("brute", Vector3(-60.0, 0.0, 60.0))
	d.zombie_killed.emit(z)
	gv3.died.emit()                              # muerte simulada (sin matar al mecha)
	GameFeelManager.report_break(Vector3.ZERO, false)
	await _seconds(0.5)
	d.wave_cleared.emit(1)
	await _frames(2)
	z.queue_free()
	_park(e)
	var top: Array = st.top_attacks(1)
	var w: Dictionary = st.waves[0] if not st.waves.is_empty() else {}
	# El pesado justo tras 3 ligeros se resuelve como remate (contexto GB4): cuenta como su tipo real.
	var heavy_family: int = int(st.attacks.get("heavy", 0)) + int(st.attacks.get("finisher", 0)) + int(st.attacks.get("launcher", 0))
	var ok_attacks: bool = int(st.attacks.get("combo", 0)) >= 3 and heavy_family >= 1 \
		and not top.is_empty() and top[0][0] == "combo" and int(st.hits.get("combo", 0)) >= 3
	var ok_misc: bool = int(st.shots.rafaga) > 0 and st.quick_boosts >= 1 and st.transforms >= 2 and st.deaths == 1 \
		and int(st.kills_by_type.get("brute", 0)) == 1 and st.breaks >= 1 and st.damage_dealt > 0.0
	var ok_wave: bool = not w.is_empty() and int(w.wave) == 1 and float(w.time) > 3.0 and int(w.deaths) == 1 and int(w.kills) == 1 and bool(w.cleared)
	var text: String = st.summary_text()
	var ok_text: bool = text.contains("Golpes más usados: Combo ligero") and text.contains("Oleada 1")
	var pm := main.get_node("PauseMenu") as PauseMenu
	pm.open()
	pm._show_page("stats")
	await _frames(2)
	var ok_menu: bool = pm._stats_label.text == text and pm.copy_summary().contains("\"golpes_top\"")
	pm.close()
	_check("Métricas: golpes por tipo (más usados), disparos, boost, transformaciones, muertes, bajas, rupturas y tiempo por oleada; resumen en la pausa",
		ok_attacks and ok_misc and ok_wave and ok_text and ok_menu,
		"golpes %s · top %s · ráfaga %d · boost %d · transf. %d · muertes %d · bajas %s · rupturas %d · oleada %s · resumen %s · menú %s" % [
			st.attacks, top, int(st.shots.rafaga), st.quick_boosts, st.transforms, st.deaths, st.kills_by_type, st.breaks, w, ok_text, ok_menu])

func _test_stats_persist() -> void:
	var st := main.get_node("MatchStats") as MatchStats
	var real_dir: String = st.out_dir
	st.out_dir = "user://stats_test/"
	for f: String in [MatchStats.LAST_FILE, MatchStats.HISTORY_FILE]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(st.out_dir + f))
	st.finished_reason = ""
	st.finish("prueba")
	var last: Variant = JSON.parse_string(FileAccess.get_file_as_string(st.out_dir + MatchStats.LAST_FILE))
	var hist1: int = st.load_history().size()
	st.finished_reason = ""
	st.finish("prueba 2")
	var hist2: int = st.load_history().size()
	var ok_last: bool = last is Dictionary and (last as Dictionary).get("fin") == "prueba" and (last as Dictionary).has("oleadas") \
		and (last as Dictionary).has("golpes_top") and (last as Dictionary).has("tiempo_por_forma_s")
	var once: bool = true
	st.finish("ignorado")  # una partida terminada no se vuelve a cerrar
	once = st.load_history().size() == hist2
	for f: String in [MatchStats.LAST_FILE, MatchStats.HISTORY_FILE]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(st.out_dir + f))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(st.out_dir))
	st.out_dir = real_dir
	st.reset()
	_check("Métricas: al terminar guarda la última partida (JSON) y la añade al historial una sola vez",
		ok_last and hist1 == 1 and hist2 == 2 and once, "última %s · historial %d→%d · sin duplicar %s" % [ok_last, hist1, hist2, once])

# =====================================================================
# Vertical slice · Etapa 2 · Pulido del GV-3 (golpes, cámara, lectura)
# =====================================================================
func _test_hit_feel() -> void:
	var F: Dictionary = MeleeSystem.FEEL
	var order_ok: bool = float(F.finisher.hitstop) > float(F.heavy.hitstop) and float(F.heavy.hitstop) > float(F.combo.hitstop) \
		and float(F.charged.hitstop) >= float(F.finisher.hitstop) and float(F.combo.trauma) < float(F.heavy.trauma) \
		and float(F.launcher.up) > 0.0 and float(F.finisher.fwd) < 0.0 and float(F.combo.fov) == 0.0
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	GameFeelManager.reset_hitstop_budget()
	var melee := _melee()
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 87.0))
	e.max_health = 9000.0
	e.health = 9000.0
	melee.last_hitstop = 0.0
	await _tap(IN.MELEE)
	await _seconds(0.35)
	var light_hs: float = melee.last_hitstop
	var light_step: MeleeStep = melee.data.combo[0]
	await _seconds(0.6)
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	GameFeelManager.reset_hitstop_budget()
	melee.last_hitstop = 0.0
	_arm_for(IN.HEAVY)
	Input.action_press(IN.HEAVY)
	await _seconds(0.08)
	Input.action_release(IN.HEAVY)   # pesado rápido (sin carga)
	await _seconds(0.6)
	var heavy_hs: float = melee.last_hitstop
	_park(e)
	var ok_light: bool = light_hs > 0.0 and absf(light_hs - light_step.hitstop * float(F.combo.hitstop)) < light_step.hitstop * 0.4
	_check("Golpes: perfil de sensación por tipo (remate/cargado > pesado > ligero; lanzador eleva, remate acerca) y el pesado congela más que el ligero",
		order_ok and ok_light and heavy_hs > light_hs, "orden %s · hit-stop ligero %.3f · pesado %.3f" % [order_ok, light_hs, heavy_hs])

func _test_hitstop_budget() -> void:
	GameFeelManager.reset_hitstop_budget()
	var cap_ok: bool = GameFeelManager.budgeted_hitstop(0.5) <= GameFeelManager.max_hitstop + 0.0001
	for k: int in 12:
		GameFeelManager.hit_stop(0.12)
		await get_tree().create_timer(0.05, true, false, true).timeout
	var used: float = GameFeelManager.hitstop_used()
	await get_tree().create_timer(0.4, true, false, true).timeout
	var restored: bool = not GameFeelManager.is_hitstop_active() and is_equal_approx(Engine.time_scale, 1.0)
	GameFeelManager.reset_hitstop_budget()
	_check("Hit-stop: tope por golpe y presupuesto por segundo (una ráfaga de golpes no traba el juego) y el tiempo vuelve a 1",
		cap_ok and used <= GameFeelManager.hitstop_budget + 0.02 and used > 0.1 and restored,
		"tope %s · congelado en 1 s %.2f (presupuesto %.2f) · restaurado %s" % [cap_ok, used, GameFeelManager.hitstop_budget, restored])

func _test_combo_reloop() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	GameFeelManager.reset_hitstop_budget()
	var melee := _melee()
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 87.0))
	e.max_health = 9000.0
	e.health = 9000.0
	var starts: Array[String] = []
	var cb := func(label: String) -> void: starts.append(label)
	melee.attack_started.connect(cb)
	var n: int = melee.data.combo.size()
	for k: int in n + 1:
		await _tap(IN.MELEE)
		await _seconds(0.16)
	await _seconds(0.9 + 0.3 * maxf(float(n - 3), 0.0))   # un combo más largo tarda más en llegar al reinicio
	melee.attack_started.disconnect(cb)
	_park(e)
	var combos: int = starts.count("combo")
	_check("Combo: el ligero pulsado en el último golpe reinicia la cadena (sin pulsación perdida ni tiempo muerto)",
		combos >= n + 1, "golpes iniciados %s (combo de %d)" % [starts, n])

func _test_camera_wall() -> void:
	var rig := gv3.camera_rig
	var b := main.find_child("High_02", true, false) as StaticBody3D
	var size: Vector3 = ((b.get_node("Shape") as CollisionShape3D).shape as BoxShape3D).size
	var c: Vector3 = b.global_position
	var near_z: float = c.z - size.z * 0.5
	# Edificio justo detrás del GV-3 (la cámara libre quedaría dentro).
	await _reset_gv3(Vector3(c.x, 0.0, near_z - 4.0))
	await _seconds(0.5)
	var cam: Vector3 = rig.camera.global_position
	var q := PhysicsPointQueryParameters3D.new()
	q.position = cam
	q.collision_mask = CollisionLayers.SCENERY
	var inside: bool = not gv3.get_world_3d().direct_space_state.intersect_point(q).is_empty()
	var blocked_d: float = rig.current_distance()
	var obs: float = rig.obstruction
	rig.trauma = 0.0
	rig.add_trauma(0.4)
	var cut_ok: bool = rig.trauma < 0.4 * (1.0 - obs * rig.obstructed_shake_cut) + 0.001 and rig.trauma < 0.4
	rig.trauma = 0.0
	# Salir a zona despejada: la cámara vuelve SUAVE a su distancia (sin salto).
	gv3.global_position = Vector3(-80.0, 0.0, 95.0)
	gv3.reset_physics_interpolation()
	await _seconds(0.12)
	var d_early: float = rig.current_distance()
	await _seconds(2.0)
	var d_late: float = rig.current_distance()
	_check("Cámara: contra un edificio se retrae sin quedar dentro, recorta la sacudida y vuelve suave al despejarse",
		not inside and cam.z < near_z and blocked_d < rig.base_spring_length * 0.5 and cut_ok and d_early < d_late and d_late > rig.base_spring_length * 0.9,
		"dentro %s · cámara z %.1f (muro %.1f) · dist. %.1f · obstrucción %.2f · sacudida recortada %s · vuelta %.1f→%.1f" % [
			inside, cam.z, near_z, blocked_d, obs, cut_ok, d_early, d_late])

func _test_trail_arc() -> void:
	var melee := _melee()
	melee.clear_trail()
	var center := Vector3(0.0, 0.0, 0.0)
	for i: int in 6:   # 6 muestras a 75° por frame (giro del corte cargado)
		var a: float = deg_to_rad(75.0 * i)
		var dir := Vector3(sin(a), 0.0, cos(a))
		melee.push_trail_sample(center + dir * 2.0 + Vector3.UP * 4.0, center + dir * 9.0 + Vector3.UP * 4.0, center)
	var pts: Array[PackedVector3Array] = melee.trail_points()
	var worst: float = 0.0
	for i: int in range(1, pts.size()):
		var v0 := Vector2(pts[i - 1][1].x, pts[i - 1][1].z)
		var v1 := Vector2(pts[i][1].x, pts[i][1].z)
		worst = maxf(worst, rad_to_deg(absf(v0.angle_to(v1))))
	melee.clear_trail()
	_check("Estela: en giros rápidos se dibuja como arco (sin plano cuadrado) y respeta el tope de segmentos",
		worst <= MeleeSystem.TRAIL_MAX_STEP_DEG + 0.5 and pts.size() <= MeleeSystem.TRAIL_MAX_POINTS,
		"peor salto %.1f° · muestras %d" % [worst, pts.size()])

func _test_combat_readability() -> void:
	# Zombi a punto de romperse: parpadeo de aviso
	var z: Zombie = await _spawn_zombie("brute", Vector3(-60.0, 0.0, 70.0))
	z.process_mode = Node.PROCESS_MODE_INHERIT
	z._break = z.data.break_gauge * 0.8
	var warned: bool = false
	for k: int in 12:
		await _frames(1)
		if z._meshes[0].material_overlay != null:
			warned = true
	z._break = 0.0
	z.queue_free()
	# HUD: con combo vivo, ayuda y botín bajan a segundo plano
	var hud := main.get_node("HUD") as HUD
	hud._combo_t = 1.0
	var dim_ok: bool = hud.combat_focus() <= 0.5
	hud._combo_t = 0.0
	var calm_ok: bool = hud.combat_focus() == 1.0
	# Táctil: ningún botón se solapa con todos visibles en varias pantallas
	var tc := main.get_node("TouchControls") as TouchControls
	var overlaps: Array = []
	for res: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2400, 1080), Vector2(1024, 768)]:
		tc.layout_for(res)
		for pair: Array in tc.overlapping_buttons(true):
			overlaps.append([res, pair])
	tc.layout_for(get_viewport().get_visible_rect().size)
	var emph_ok: bool = TouchControls.button_emphasis(&"lock") < TouchControls.button_emphasis(&"melee")
	# Arena: bordes de coberturas con MultiMesh (2 llamadas de dibujo)
	var edges := main.find_child("CoverEdges", true, false) as MultiMeshInstance3D
	var skirts := main.find_child("CoverSkirts", true, false) as MultiMeshInstance3D
	var arena_ok: bool = edges != null and skirts != null and edges.multimesh.instance_count == 8 and skirts.multimesh.instance_count == 6
	# GV-3: sin empuje, las llamas de la mochila no se ven (antes eran discos blancos)
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	await _seconds(0.4)
	var flames_hidden: bool = true
	for f: Node3D in gv3._flames_robot:
		flames_hidden = flames_hidden and not f.visible
	_check("Lectura: aviso de ruptura en el zombi, HUD atenuado en combo, botones táctiles sin solapes, bordes de cobertura (MultiMesh) y toberas limpias en reposo",
		warned and dim_ok and calm_ok and overlaps.is_empty() and emph_ok and arena_ok and flames_hidden,
		"aviso %s · HUD %s/%s · solapes %s · jerarquía %s · arena %s · llamas ocultas %s" % [warned, dim_ok, calm_ok, overlaps, emph_ok, arena_ok, flames_hidden])

# =====================================================================
# Etapa 3 · Armas con retroceso, salva aérea + Temperatura, vehículo
# =====================================================================
func _weapons() -> WeaponSystem:
	return gv3.get_node("WeaponSystem") as WeaponSystem

func _test_weapon_recoil() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var w := _weapons()
	w.heat = 0.0
	w.overheated = false
	var mount := w._recoil[&"Muzzle_Primary"].node as Node3D
	var base: Transform3D = w._recoil[&"Muzzle_Primary"].base
	# Ráfaga: patada corta
	var peak_p: float = 0.0
	Input.action_press(IN.FIRE_PRIMARY)
	for k: int in 12:
		await _frames(1)
		peak_p = maxf(peak_p, w.recoil_offset(&"Muzzle_Primary"))
	Input.action_release(IN.FIRE_PRIMARY)
	await _seconds(0.8)
	var settled_p: float = absf(w.recoil_offset(&"Muzzle_Primary"))
	var back_home: bool = mount.transform.origin.distance_to(base.origin) < 0.02
	# Cañón: patada larga y cabeceo
	var peak_s: float = 0.0
	var pitch_s: float = 0.0
	w._secondary_cd = 0.0
	await _tap(IN.FIRE_SECONDARY)
	for k: int in 20:
		await _frames(1)
		peak_s = maxf(peak_s, w.recoil_offset(&"Muzzle_Secondary"))
		pitch_s = maxf(pitch_s, absf(w.recoil_pitch(&"Muzzle_Secondary")))
	await _seconds(1.2)
	var settled_s: float = absf(w.recoil_offset(&"Muzzle_Secondary"))
	# Vehículo: bocas dobles alternan
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.2)
	w.heat = 0.0
	w.overheated = false
	var got_l: bool = false
	var got_r: bool = false
	Input.action_press(IN.FIRE_PRIMARY)
	for k: int in 30:
		await _frames(1)
		got_l = got_l or w.recoil_offset(&"JetMuzzle_L") > 0.03
		got_r = got_r or w.recoil_offset(&"JetMuzzle_R") > 0.03
	Input.action_release(IN.FIRE_PRIMARY)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.3)
	w.heat = 0.0
	w.overheated = false
	_check("Armas: retroceso físico (ráfaga corta, cañón largo con cabeceo), vuelve a su base amortiguado y las bocas dobles del vehículo alternan",
		peak_p > 0.05 and peak_s > peak_p * 1.5 and pitch_s > deg_to_rad(3.0) and settled_p < 0.01 and settled_s < 0.02 and back_home and got_l and got_r,
		"ráfaga %.2f m · cañón %.2f m / %.1f° · reposo %.3f/%.3f · base %s · vehículo L %s R %s" % [
			peak_p, peak_s, rad_to_deg(pitch_s), settled_p, settled_s, back_home, got_l, got_r])

func _test_salvo() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	# Armado limpio: el botín aleatorio de pruebas anteriores (p. ej. Cañón refrigerado,
	# −35 % de calor) cambiaba el calor esperado según la semilla → prueba frágil en CI.
	_clear_build(gv3.get_node("Build") as BuildManager)
	await _frames(2)
	var w := _weapons()
	w.heat = 0.0
	w.overheated = false
	w._salvo_cd = 0.0
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 50.0))
	e.max_health = 9000.0
	e.health = 9000.0
	await _frames(3)
	w._set_target(e, true)
	var fired: Array[int] = []
	var cb := func(n: int) -> void: fired.append(n)
	w.salvo_fired.connect(cb)
	await _tap(IN.SALVO)
	await _frames(3)
	var heat_after: float = w.heat
	await _tap(IN.SALVO)          # en recarga: no lanza otra
	await _seconds(3.0)
	var dmg: float = 9000.0 - e.health
	# Sin blanco: converge en una zona frente al mecha
	w._set_target(null, false)
	w._salvo_cd = 0.0
	w.heat = 0.0
	var res: String = w.use_salvo()
	var zone: Node3D = w._salvo_target
	var zd: float = Vector2(zone.global_position.x - gv3.global_position.x, zone.global_position.z - gv3.global_position.z).length() if is_instance_valid(zone) else -1.0
	await _seconds(2.5)
	w.salvo_fired.disconnect(cb)
	_park(e)
	w.heat = 0.0
	w.overheated = false
	_check("Salva aérea: 8 misiles en parábola convergen en el blanco (daño), suben la Temperatura, respetan la recarga y sin blanco convergen frente al mecha",
		fired.size() == 2 and fired[0] == w.salvo_count and dmg >= w.salvo_damage * 4.0 and heat_after >= w.salvo_heat * w.heat_mult * 0.9 \
			and res == "salvo" and zd >= w.salvo_zone_min - 0.5 and zd <= w.salvo_zone_max + 0.5,
		"salvas %s · daño %.0f · temperatura %.0f · sin blanco: %s a %.0f m" % [fired, dmg, heat_after, res, zd])

func _test_heat_purge() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	_clear_build(gv3.get_node("Build") as BuildManager)
	await _frames(2)
	var w := _weapons()
	w.heat = 0.0
	w.overheated = false
	await _tap(IN.QUICK_BOOST)
	await _frames(2)
	var boost_heat_ok: bool = w.heat >= w.boost_heat * w.heat_mult * 0.8
	await _seconds(0.6)
	# Sobrecalentar: armas y salva bloqueadas, boost más caro
	w.heat = 98.0
	w.add_heat(5.0)
	var zone2: bool = w.heat_zone() == 2 and w.overheated
	var cost_up: bool = gv3.boost_cost() > gv3.boost_energy_cost
	var shots: Array[bool] = []
	var cbf := func(h: bool) -> void: shots.append(h)
	w.fired.connect(cbf)
	w._secondary_cd = 0.0
	await _tap(IN.FIRE_SECONDARY)
	await _frames(3)
	w.fired.disconnect(cbf)
	var hud := main.get_node("HUD") as HUD
	await _frames(2)
	var hud_ok: bool = hud._heat_label.text.contains("PURGA")
	# Purga con zombis alrededor
	var zs: Array[Zombie] = []
	for i: int in 3:
		var a: float = TAU * float(i) / 3.0
		zs.append(await _spawn_zombie("brute", gv3.global_position + Vector3(cos(a), 0.0, sin(a)) * 7.0))
	await _frames(2)
	var hp0: float = 0.0
	for z: Zombie in zs:
		hp0 += z.health
	var purges: Array = []
	var cbp := func(h: float, n: int) -> void: purges.append([h, n])
	w.purged.connect(cbp)
	await _tap(IN.SALVO)
	await _frames(3)
	w.purged.disconnect(cbp)
	var hp1: float = 0.0
	for z: Zombie in zs:
		hp1 += z.health if is_instance_valid(z) else 0.0
	var after_heat: float = w.heat
	var cleared: bool = not w.overheated and w.heat_zone() == 0
	for z: Zombie in zs:
		if is_instance_valid(z):
			z.queue_free()
	# Con calor medio la tecla lanza la salva, no la purga
	await _seconds(1.1)
	w._purge_cd = 0.0   # la recarga de 1 s se estira con el hit-stop: no depender del reloj
	w.heat = 50.0
	var label_mid: String = w.salvo_label()
	w.heat = 80.0
	var label_hot: String = w.salvo_label()
	w.heat = 0.0
	w.overheated = false
	_check("Temperatura única: el boost calienta; a 100 bloquea armas y encarece el boost; la purga (≥ 75 %) daña alrededor y vacía el calor; HUD avisa PURGA",
		boost_heat_ok and zone2 and cost_up and shots.is_empty() and hud_ok and purges.size() == 1 and int(purges[0][1]) >= 2 \
			and hp1 < hp0 and after_heat == 0.0 and cleared and label_mid == "SALVA" and label_hot == "PURGA",
		"boost %s · sobrecal. %s · coste %s · disparos bloqueados %s · HUD %s · purga %s · vida %.0f→%.0f · calor %.0f · etiquetas %s/%s" % [
			boost_heat_ok, zone2, cost_up, shots.is_empty(), hud_ok, purges, hp0, hp1, after_heat, label_mid, label_hot])

func _test_vehicle_trails() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var rib := FXRibbons.instance()
	FX.ribbon_clear_all()
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.2)
	Input.action_press(IN.MOVE_FORWARD)
	Input.action_press(IN.JUMP_ASCEND)
	await _seconds(1.6)
	Input.action_release(IN.JUMP_ASCEND)
	var owned: int = rib.owned_count(gv3)
	var drawn: int = rib.active_count()
	# Curva: girar la cámara obliga al caza a virar (inclinación dinámica)
	var bank: float = 0.0
	for k: int in 40:
		gv3.camera_rig.yaw += 0.035
		await _frames(1)
		bank = maxf(bank, absf(gv3.vehicle_bank_deg()))
	Input.action_release(IN.MOVE_FORWARD)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.1)
	var owned_after: int = rib.owned_count(gv3)
	await _seconds(0.8)
	var drawn_after: int = rib.active_count()
	# clear_all corta todo al instante (reinicio de oleada)
	FX.ribbon_feed(gv3, 0, gv3.global_position, 1.0, Color.WHITE)
	FX.ribbon_feed(gv3, 0, gv3.global_position + Vector3.FORWARD * 3.0, 1.0, Color.WHITE)
	await _frames(2)
	FX.ribbon_clear_all()
	await _frames(1)
	var cleared: int = rib.active_count()
	_check("Vehículo: estelas de propulsión con el pool de cintas, inclinación dinámica al virar y sin colas al volver a robot o reiniciar",
		owned >= 2 and drawn >= 2 and bank > 12.0 and owned_after == 0 and drawn_after == 0 and cleared == 0 \
			and rib.get_child_count() == FXRibbons.MAX_RIBBONS,
		"cintas propias %d (dibujadas %d) · inclinación %.0f° · tras robot %d/%d · tras limpiar %d · pool %d" % [
			owned, drawn, bank, owned_after, drawn_after, cleared, rib.get_child_count()])

func _test_ram_dash() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var ab := gv3.get_node("VehicleAbility") as VehicleAbility
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.2)
	# Lento: el boost NO es embestida
	var starts: Array[int] = []
	var cbs := func() -> void: starts.append(1)
	ab.ram_dash_started.connect(cbs)
	gv3.energy = gv3.max_energy
	await _tap(IN.QUICK_BOOST)
	await _seconds(0.6)
	var slow_ram: int = starts.size()
	# Rápido: embestida con enemigo delante a la altura del caza
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(1.4)
	var e := _enemy("Enemy_Static")
	var fwd: Vector3 = Vector3(gv3.velocity.x, 0.0, gv3.velocity.z).normalized()
	e.process_mode = Node.PROCESS_MODE_INHERIT   # desactivado saldría del espacio físico
	e.max_health = 9000.0
	e.health = 9000.0
	e.global_position = gv3.global_position + fwd * 14.0 + Vector3.DOWN * 2.0
	e.velocity = Vector3.ZERO
	e.reset_physics_interpolation()
	gv3.energy = gv3.max_energy
	var ready_fast: bool = ab.ram_dash_ready()
	await _tap(IN.QUICK_BOOST)
	await _seconds(0.5)
	Input.action_release(IN.MOVE_FORWARD)
	var fast_ram: int = starts.size() - slow_ram
	var hits: int = ab.ram_last_hits
	var dmg: float = 9000.0 - e.health
	ab.ram_dash_started.disconnect(cbs)
	_park(e)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.3)
	_check("Embestida con estela: Quick Boost en vehículo a alta velocidad barre y daña al frente (lento = boost normal); R intacta",
		slow_ram == 0 and ready_fast and fast_ram == 1 and hits >= 1 and dmg > 0.0 and ab.kind != ChassisData.VehicleSpecial.NONE,
		"lento %d · listo %s · embestidas %d · impactos %d · daño %.0f" % [slow_ram, ready_fast, fast_ram, hits, dmg])

# =====================================================================
# Etapa 4 · Peso y carga del armado
# =====================================================================
func _part(id: String) -> PartData:
	return load("res://data/parts/%s.tres" % id) as PartData

func _clear_build(build: BuildManager) -> void:
	for p: Node in get_tree().get_nodes_in_group(&"pickups"):
		p.queue_free()
	for slot: int in PartData.Slot.size():
		build.unequip(slot as PartData.Slot)

func _test_load_formula() -> void:
	var c := ChassisData.new()
	c.base_mass = 40.0
	c.mass_limit = 78.0
	c.en_capacity = 70.0
	var light := PartData.new()
	light.mass = 10.0
	light.en_load = 20.0
	var under: Dictionary = LoadModel.compute(c, [light])
	var under_mods: Dictionary = LoadModel.modifiers(under)
	# 40 + 57,5 = 97,5 t → 125 % → pen 0,5 · EN 105/70 = 150 % → pen_en 1
	var heavy := PartData.new()
	heavy.mass = 57.5
	heavy.en_load = 105.0
	var over: Dictionary = LoadModel.compute(c, [heavy])
	var m: Dictionary = LoadModel.modifiers(over)
	var exact: bool = is_equal_approx(float(over.pen), 0.5) and is_equal_approx(float(m[&"walk_speed"]), -0.175) \
		and is_equal_approx(float(m[&"boost_energy_cost"]), 0.30) and is_equal_approx(float(m[&"boost_distance"]), -0.15) \
		and is_equal_approx(float(m[&"turn_speed"]), -0.20) and is_equal_approx(float(m[&"energy_regen"]), -0.5)
	# Reactor: la capacidad extra absorbe la carga
	var reactor := PartData.new()
	reactor.mass = 0.0
	reactor.en_load = 0.0
	reactor.en_capacity_bonus = 40.0
	var with_reactor: Dictionary = LoadModel.compute(c, [heavy, reactor])
	var extreme := PartData.new()
	extreme.mass = 500.0
	var cap_m: Dictionary = LoadModel.modifiers(LoadModel.compute(c, [extreme]))
	_check("Peso: fórmula exacta (sin penalización bajo el límite; al 125 % velocidad −17,5 %, boost +30 % coste/−15 % distancia, giro −20 %; EN al 150 % recarga −50 %; tope 65 %)",
		float(under.pen) == 0.0 and under_mods.is_empty() and exact and float(with_reactor.en_ratio) < float(over.en_ratio) \
			and is_equal_approx(float(cap_m[&"walk_speed"]), -0.35),
		"bajo %s · al 125 %% %s · reactor EN %.2f→%.2f · extremo %.2f" % [under_mods, m, float(over.en_ratio), float(with_reactor.en_ratio), float(cap_m[&"walk_speed"])])

func _test_load_applied() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var build := gv3.get_node("Build") as BuildManager
	_clear_build(build)
	await _frames(2)
	var hud := main.get_node("HUD") as HUD
	var w0: float = gv3.walk_speed
	var c0: float = gv3.boost_energy_cost
	var d0: float = gv3.boost_distance
	var r0: float = gv3.energy_regen
	var t0: float = gv3.turn_speed
	var calm_hud: bool = not hud.is_overload_warning()
	var states: Array[Dictionary] = []
	var cb := func(st: Dictionary) -> void: states.append(st)
	build.load_changed.connect(cb)
	for id: String in ["head_commander", "torso_reinforced", "arms_shield", "legs_glide", "pack_missiles", "melee_vibro", "ranged_rail"]:
		build.equip(_part(id))
	await _frames(2)
	var st: Dictionary = build.load_state()
	var m: Dictionary = LoadModel.modifiers(st)
	var exp_w: float = w0 * (1.0 + float(m.get(&"walk_speed", 0.0)))
	var exp_c: float = c0 * (1.0 + float(m.get(&"boost_energy_cost", 0.0)))
	var exp_r: float = r0 * (1.0 + float(m.get(&"energy_regen", 0.0)))
	var applied: bool = bool(st.overloaded) and absf(gv3.walk_speed - exp_w) < 0.01 and absf(gv3.boost_energy_cost - exp_c) < 0.01 \
		and gv3.walk_speed < w0 and gv3.boost_energy_cost > c0 and gv3.boost_distance < d0 and gv3.turn_speed < t0 \
		and (not bool(st.en_overloaded) or absf(gv3.energy_regen - exp_r) < 0.01)
	var hud_warn: bool = hud.is_overload_warning() and hud._mass_label.text.contains("%d/%d" % [roundi(float(st.mass)), roundi(float(st.mass_limit))])
	# Cambiar a un chasis más ligero (menos límite) con las mismas piezas → más penalización
	gv3.apply_chassis(_chassis("sr5"))
	await _frames(2)
	var st_sr: Dictionary = build.load_state()
	var sr_ok: bool = float(st_sr.mass_limit) == _chassis("sr5").mass_limit and float(st_sr.pen) > float(st.pen) \
		and float(states[states.size() - 1].mass_limit) == float(st_sr.mass_limit) and hud._mass_label.text.contains("/%d" % roundi(float(st_sr.mass_limit)))
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(2)
	_clear_build(build)
	await _frames(2)
	build.load_changed.disconnect(cb)
	var restored: bool = absf(gv3.walk_speed - w0) < 0.001 and absf(gv3.boost_energy_cost - c0) < 0.001 and absf(gv3.boost_distance - d0) < 0.001 \
		and absf(gv3.energy_regen - r0) < 0.001 and absf(gv3.turn_speed - t0) < 0.001 and not hud.is_overload_warning()
	_check("Peso aplicado: sobrecarga real baja velocidad/giro/distancia y sube el coste del boost según la fórmula; HUD avisa; cambiar de chasis recalcula; al quitar piezas se restaura todo",
		calm_hud and applied and hud_warn and sr_ok and restored,
		"peso %.0f/%.0f t (%.0f %%) · EN %.0f/%.0f · marcha %.1f→%.1f · coste boost %.1f→%.1f · HUD %s · SR-5 pen %.2f→%.2f %s · restaurado %s" % [
			float(st.mass), float(st.mass_limit), float(st.mass_ratio) * 100.0, float(st.en_load), float(st.en_capacity),
			w0, gv3.walk_speed if false else exp_w, c0, exp_c, hud_warn, float(st.pen), float(st_sr.pen), sr_ok, restored])

func _test_load_auto_salvage() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var build := gv3.get_node("Build") as BuildManager
	_clear_build(build)
	gv3.apply_chassis(_chassis("sr5"))
	await _frames(2)
	for id: String in ["head_commander", "torso_reinforced", "arms_shield", "pack_missiles", "ranged_rail"]:
		build.equip(_part(id))
	var before: Dictionary = build.load_state()
	var glide := _part("legs_glide")
	var preview: Dictionary = build.load_preview(glide)
	var rejected: Array = []
	var cb := func(p: PartData, after: Dictionary) -> void: rejected.append([p.id, after.mass_ratio])
	build.part_overload_salvaged.connect(cb)
	gv3.burst = 0.0
	var equipped: bool = build.offer(glide)
	await _frames(2)
	var hud := main.get_node("HUD") as HUD
	var feed_title: String = (hud._feed[0].title as Label).text
	var burst_gain: bool = gv3.burst > 0.0
	# Una pieza que ALIVIA la carga sí se equipa aunque siga en sobrecarga
	# (torso reactor: raro y 1 t más liviano que el reforzado común).
	var reactor := _part("torso_reactor")
	var relief: bool = build.offer(reactor) and build.part_in(PartData.Slot.TORSO) == reactor
	build.part_overload_salvaged.disconnect(cb)
	_clear_build(build)
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(2)
	_check("Botín con peso: una pieza que dejaría el armado > 110 % se recicla en Burst y el HUD explica el motivo; una que alivia la carga sí se equipa",
		float(preview.mass_ratio) > LoadModel.AUTO_EQUIP_MAX and not equipped and rejected.size() == 1 and burst_gain \
			and feed_title.begins_with("RECICLADA POR PESO") and build.part_in(PartData.Slot.LEGS) == null and relief,
		"antes %.0f %% · con planeadores %.0f %% · equipada %s · aviso «%s» · burst %s · alivio %s" % [
			float(before.mass_ratio) * 100.0, float(preview.mass_ratio) * 100.0, equipped, feed_title, burst_gain, relief])

func _test_load_floor_and_stats() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var build := gv3.get_node("Build") as BuildManager
	_clear_build(build)
	var st := main.get_node("MatchStats") as MatchStats
	var ov0: float = st.overload_time
	# Suelo: con otro malus de −30 % a la marcha y sobrecarga máxima, nunca < 60 %
	var limit0: float = gv3.chassis.mass_limit
	gv3.chassis.mass_limit = 30.0
	build.equip(_part("arms_shield"))
	var sb := StatBlock.new()
	sb.set_base({&"walk_speed": 10.0})
	sb.add_modifier(&"walk_speed", -0.3, true)
	build.contribute(sb)
	var floor_ok: bool = sb.value(&"walk_speed") >= 10.0 * LoadModel.MIN_SPEED_FACTOR - 0.001
	var walk_over: float = gv3.walk_speed
	var base_walk: float = float(gv3.stats.base.get(&"walk_speed", 17.0))
	var moving: bool = absf(walk_over - base_walk * (1.0 - LoadModel.SPEED_PEN)) < 0.05 and walk_over >= base_walk * LoadModel.MIN_SPEED_FACTOR
	await _seconds(0.6)   # en sobrecarga: MatchStats acumula tiempo
	var ov1: float = st.overload_time
	gv3.chassis.mass_limit = limit0
	_clear_build(build)
	await _frames(2)
	var d: Dictionary = st.to_dict()
	var keys_ok: bool = d.has("peso_medio_t") and d.has("tiempo_sobrecarga_s") and d.has("recicladas_por_peso") and float(d.peso_medio_t) > 0.0
	_check("Peso: tope de velocidad (nunca < 60 % aunque se combinen malus, nunca inmoviliza) y MatchStats registra peso medio y tiempo en sobrecarga",
		floor_ok and moving and ov1 > ov0 + 0.3 and keys_ok and st.summary_text().contains("Peso medio"),
		"marcha con malus %.2f/10 · velocidad real %.1f · sobrecarga %.1f→%.1f s · claves %s" % [sb.value(&"walk_speed"), walk_over, ov0, ov1, keys_ok])


# =====================================================================
# Etapa 4.5 · Táctil pro
# =====================================================================
func _tc() -> TouchControls:
	return main.get_node("TouchControls") as TouchControls

func _tc_on() -> TouchControls:
	var tc := _tc()
	tc.force_enabled = true
	tc.enabled = true
	tc.visible = true
	tc.gesture_counts.clear()
	var hud := main.get_node("HUD") as HUD
	if hud.is_picker_open():
		hud._close_picker()
	return tc

func _tc_off() -> void:
	var tc := _tc()
	tc._release_everything()
	tc.force_enabled = false
	tc.enabled = false
	tc.visible = false

func _btn_pos(tc: TouchControls, id: StringName) -> Vector2:
	tc._layout()
	for b: Dictionary in tc._buttons:
		if b.id == id:
			return b.pos
	return Vector2(-1, -1)

## Sin solapes ni botones fuera de pantalla o sobre el joystick en 19,5:9, 20:9 y
## tablet 4:3, para los tres presets; Zurdo es el espejo de Clásico.
func _test_touch_layout_screens() -> void:
	var tc := _tc()
	var tl: TouchLayout = Settings.touch_layout
	var saved := TouchLayout.new()
	saved.copy_from(tl)
	var problems: Array = []
	var screens: Array[Vector2] = [Vector2(2340, 1080), Vector2(2400, 1080), Vector2(1920, 1440), Vector2(1920, 1080)]
	for p: int in 3:
		tl.apply_preset(p as TouchLayout.Preset)
		for s: Vector2 in screens:
			for pr: Array in tc.layout_problems(s):
				problems.append([TouchLayout.PRESET_NAMES[p], s, pr])
	# Espejo del zurdo: DISPARO a la izquierda, joystick a la derecha.
	var s0 := Vector2(2340, 1080)
	tl.apply_preset(TouchLayout.Preset.CLASSIC)
	var fire_c: Vector2 = tl.resolve(s0)[&"fire"].pos
	tl.apply_preset(TouchLayout.Preset.LEFTY)
	var fire_l: Vector2 = tl.resolve(s0)[&"fire"].pos
	var mirror_ok: bool = is_equal_approx(fire_l.x, s0.x - fire_c.x) and is_equal_approx(fire_l.y, fire_c.y) \
		and tl.in_joystick_zone(Vector2(s0.x * 0.9, s0.y * 0.7), s0) and not tl.in_joystick_zone(Vector2(s0.x * 0.1, s0.y * 0.7), s0)
	# Pro (garra): BOOST y SALTO arriba (índice), DISPARO abajo (pulgar).
	tl.apply_preset(TouchLayout.Preset.PRO)
	var pro: Dictionary = tl.resolve(s0)
	var claw_ok: bool = (pro[&"boost"].pos as Vector2).y < s0.y * 0.3 and (pro[&"jump"].pos as Vector2).y < s0.y * 0.3 \
		and (pro[&"fire"].pos as Vector2).y > s0.y * 0.6
	tl.copy_from(saved)
	tc._layout()
	_check("Táctil pro: presets Clásico/Pro/Zurdo sin solapes en 19,5:9, 20:9 y tablet; zurdo en espejo; garra con boost arriba",
		problems.is_empty() and mirror_ok and claw_ok,
		"problemas %s · espejo %s · garra %s" % [problems, mirror_ok, claw_ok])

## Guardar/cargar la distribución y el editor de botones desde la pausa.
func _test_touch_layout_save_and_editor() -> void:
	await _reset_gv3()
	var tc := _tc_on()
	var tl: TouchLayout = Settings.touch_layout
	var saved := TouchLayout.new()
	saved.copy_from(tl)
	var old_path: String = Settings.touch_file_path
	Settings.touch_file_path = "user://test_controles.cfg"
	# 1) Guardar y cargar.
	tl.apply_preset(TouchLayout.Preset.PRO)
	tl.opacity = 0.55
	tl.deadzone = 0.2
	tl.look_sens_y = 1.7
	tl.set_button_pos(&"fire", Vector2(1500, 700), Vector2(1920, 1080))
	tl.set_button_scale(&"fire", 1.3)
	tl.save(Settings.touch_file_path)
	var other := TouchLayout.new()
	var loaded: bool = other.load_from(Settings.touch_file_path)
	var r1: Dictionary = tl.resolve(Vector2(1920, 1080))
	var r2: Dictionary = other.resolve(Vector2(1920, 1080))
	var save_ok: bool = loaded and other.preset == TouchLayout.Preset.PRO and is_equal_approx(other.opacity, 0.55) \
		and is_equal_approx(other.deadzone, 0.2) and is_equal_approx(other.look_sens_y, 1.7) \
		and (r2[&"fire"].pos as Vector2).distance_to(Vector2(1500, 700)) < 1.0 \
		and is_equal_approx(float(r2[&"fire"].r), float(r1[&"fire"].r))
	# 2) Editor: Pausa → Editar botones; arrastrar ESPADA; Listo guarda y vuelve a Ajustes.
	tl.apply_preset(TouchLayout.Preset.CLASSIC)
	var pm := main.get_node("PauseMenu") as PauseMenu
	pm.open()
	await _frames(2)
	pm._show_page("settings")
	pm.start_touch_edit()
	await _frames(2)
	var editing_ok: bool = tc.edit_mode and not pm.visible and get_tree().paused and pm.is_editing_touch()
	var from: Vector2 = _btn_pos(tc, &"melee")
	var to := from + Vector2(-200, -120)
	_touch(0, from, true)
	_drag(0, to, to - from)
	_touch(0, to, false)
	await _frames(2)
	var moved_ok: bool = _btn_pos(tc, &"melee").distance_to(to) < 2.0 and tc.edit_selected() == &"melee"
	tc._edit_size.value = 1.4   # deslizador de tamaño del botón elegido
	var size_ok: bool = is_equal_approx(tl.button_scale(&"melee"), 1.4)
	tc.end_edit()
	await _frames(2)
	var back_ok: bool = not tc.edit_mode and pm.visible and (pm._pages["settings"] as Control).visible
	var disk := TouchLayout.new()
	var disk_ok: bool = disk.load_from(Settings.touch_file_path) and disk.custom.has(&"melee")
	pm.close()
	await _frames(2)
	tl.copy_from(saved)
	Settings.touch_file_path = old_path
	_tc_off()
	_check("Táctil pro: guardar/cargar distribución (preset, opacidad, zona muerta, cámara, posición y tamaño) y editor en Pausa",
		save_ok and editing_ok and moved_ok and size_ok and back_ok and disk_ok and not get_tree().paused,
		"guardado %s · editor abierto %s · arrastre %s · tamaño %s · vuelve a Ajustes %s · en disco %s" % [save_ok, editing_ok, moved_ok, size_ok, back_ok, disk_ok])

## Gestos: deslizar = Quick Boost (sin girar la cámara), doble toque = fijar,
## mantener ESPADA = pesado cargado; joystick con zona muerta y sprint al borde.
func _test_touch_gestures() -> void:
	await _reset_gv3()
	var tc := _tc_on()
	var size: Vector2 = get_viewport().get_visible_rect().size
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 80.0))
	e.health = e.max_health
	# Deslizar rápido en la zona de mirar.
	var yaw0: float = gv3.camera_rig.yaw
	var lp := Vector2(size.x * 0.6, size.y * 0.3)
	_touch(1, lp, true)
	_drag(1, lp + Vector2(0, -320), Vector2(0, -320))
	_touch(1, lp + Vector2(0, -320), false)
	var boosted: bool = false
	for i: int in 8:
		await _frames(1)
		boosted = boosted or gv3.state_machine.current_name() == &"QuickBoost"
	var swipe_ok: bool = boosted and int(tc.gesture_counts.get(&"swipe_boost", 0)) == 1 \
		and absf(wrapf(gv3.camera_rig.yaw - yaw0, -PI, PI)) < 0.01
	await _seconds(0.6)
	# Doble toque = fijar blanco (desde la posición inicial, con el blanco delante).
	await _reset_gv3()
	e.global_position = Vector3(-80.0, 0.0, 80.0)
	e.velocity = Vector3.ZERO
	await _frames(2)
	var lp2 := Vector2(size.x * 0.62, size.y * 0.35)
	for i: int in 2:
		_touch(1, lp2, true)
		await _frames(2)
		_touch(1, lp2, false)
		await _frames(3)
	await _frames(4)
	var lock_ok: bool = int(tc.gesture_counts.get(&"double_tap_lock", 0)) == 1 and is_instance_valid(gv3.camera_rig.lock_target)
	if is_instance_valid(gv3.camera_rig.lock_target):
		await _tap(IN.LOCK_ON)
	await _seconds(0.3)
	# Mantener ESPADA = pesado (carga) mientras se mantiene.
	gv3.loadout.set_loadout(Loadout.Set.BLADE)   # E19: los golpes son del equipo de espada
	await _frames(2)
	var mp: Vector2 = _btn_pos(tc, &"melee")
	_touch(2, mp, true)
	await _seconds(0.5)
	var heavy_held: bool = Input.is_action_pressed(&"heavy") and int(tc.gesture_counts.get(&"hold_charge", 0)) == 1
	_touch(2, mp, false)
	await _frames(2)
	var heavy_released: bool = not Input.is_action_pressed(&"heavy")
	await _seconds(1.5)
	# Joystick: un toque mínimo no mueve (zona muerta); empujar al borde = sprint.
	await _reset_gv3()
	var jo := Vector2(size.x * 0.15, size.y * 0.7)
	_touch(0, jo, true)
	_drag(0, jo + Vector2(0, -8), Vector2(0, -8))
	await _frames(2)
	var dead_ok: bool = tc.joystick_vector() == Vector2.ZERO
	_drag(0, jo + Vector2(0, -260), Vector2(0, -252))
	await _seconds(0.6)
	var sprint_ok: bool = tc.is_sprinting() and gv3.touch_sprint and is_equal_approx(gv3.sprint_factor(), MechaController.TOUCH_SPRINT_MULT)
	var speed_sprint: float = Vector2(gv3.velocity.x, gv3.velocity.z).length()
	_touch(0, jo + Vector2(0, -260), false)
	await _frames(2)
	var sprint_off: bool = not gv3.touch_sprint
	e.process_mode = Node.PROCESS_MODE_DISABLED
	_tc_off()
	_check("Táctil pro: deslizar = boost sin girar cámara, doble toque = fijar, mantener ESPADA = carga, zona muerta y sprint al borde",
		swipe_ok and lock_ok and heavy_held and heavy_released and dead_ok and sprint_ok and sprint_off and speed_sprint > gv3.walk_speed * 1.05,
		"deslizar %s · fijar %s (toques %d) · carga %s/%s · zona muerta %s · sprint %s (%.1f m/s vs %.1f) · se apaga %s" % [swipe_ok, lock_ok, int(tc.gesture_counts.get(&"double_tap_lock", 0)), heavy_held, heavy_released, dead_ok, sprint_ok, speed_sprint, gv3.walk_speed, sprint_off])

## Mando: se oculta lo táctil al conectarlo o usarlo; con PlayStation el HUD muestra
## sus símbolos. Vibración en golpe/BREAK/purga/daño. Botones contextuales por forma.
func _test_touch_pad_and_haptics() -> void:
	await _reset_gv3()
	var tc := _tc_on()
	tc.force_enabled = false
	var hud := main.get_node("HUD") as HUD
	# Vibración (cuenta aunque no haya hardware).
	Haptics.reset()
	Haptics.enabled = true
	_gfm().break_registered.emit(gv3.global_position, false)
	_gfm().player_damaged.emit(10.0, gv3.global_position)
	(gv3.get_node("WeaponSystem") as WeaponSystem).purged.emit(40.0, 2)
	_melee().hit_landed.emit(gv3, 10.0, false)
	var hap_ok: bool = int(Haptics.counts.get(&"break", 0)) == 1 and int(Haptics.counts.get(&"damage", 0)) == 1 \
		and int(Haptics.counts.get(&"purge", 0)) == 1 and int(Haptics.counts.get(&"hit", 0)) == 1
	gv3.loadout.set_loadout(Loadout.Set.BLADE)   # E19: los golpes son del equipo de espada
	await _frames(2)
	# Contextuales: en vehículo no hay ESPADA/PESADO.
	tc._layout()
	var melee_b: Dictionary = {}
	for b: Dictionary in tc._buttons:
		if b.id == &"melee":
			melee_b = b
	var robot_vis: bool = tc._button_visible(melee_b)
	gv3.complete_transform(MechaController.Mode.JET)
	var jet_hidden: bool = not tc._button_visible(melee_b)
	gv3.complete_transform(MechaController.Mode.ROBOT)
	# Conectar un mando oculta lo táctil; tocar la pantalla lo devuelve.
	tc._on_joy_connection(0, true)
	var hidden_conn: bool = not tc.enabled and not tc.visible
	_touch(0, Vector2(10, 10), true)
	_touch(0, Vector2(10, 10), false)
	var back_touch: bool = tc.enabled and tc.visible
	# Pulsar un botón del mando también lo oculta.
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_A
	jb.pressed = true
	tc._input(jb)
	var hidden_btn: bool = not tc.enabled and not tc.visible
	# Mando PlayStation: ✕ ○ □ △ dibujados en la ayuda y R1/R2/L2 en las fichas.
	PadGlyphs.force_style = PadGlyphs.Style.PLAYSTATION
	hud._pad_active = true
	hud._update_hint(0.0)
	hud._show_hint()
	var ps_ok: bool = hud.hint_uses_ps_glyphs() and hud._special_key.text == "R1" and hud._fire_key.text == "R2" \
		and not hud.hint_plain_text().contains(" X ") and PadGlyphs.texture(&"triangle").get_width() == 48 \
		and PadGlyphs.is_playstation_name("Wireless Controller (STANDARD GAMEPAD Vendor: 054c Product: 09cc)")
	PadGlyphs.force_style = PadGlyphs.Style.XBOX
	hud._update_hint(0.0)
	hud._show_hint()
	var xbox_ok: bool = not hud.hint_uses_ps_glyphs() and hud._special_key.text == "RB"
	PadGlyphs.force_style = -1
	hud._pad_active = false
	hud._update_hint(0.0)
	hud._hint_t = 0.0
	_tc_off()
	_check("Táctil pro: mando oculta lo táctil (conectar/pulsar), símbolos PlayStation en HUD, vibración y botones contextuales",
		hap_ok and robot_vis and jet_hidden and hidden_conn and back_touch and hidden_btn and ps_ok and xbox_ok,
		"vibración %s · contextual %s/%s · ocultar al conectar %s · vuelve al tocar %s · ocultar al pulsar %s · PS %s · Xbox %s" % [hap_ok, robot_vis, jet_hidden, hidden_conn, back_touch, hidden_btn, ps_ok, xbox_ok])


# =====================================================================
# Chasis Kage-Pyro (Shinobi-07)
# =====================================================================
func _mesh_count(n: Node) -> int:
	return n.find_children("*", "MeshInstance3D", true, false).size()

## Mallas que se dibujan en la forma más cargada (solo se ve una forma a la vez;
## las piezas ocultas en reposo, como los escapes del Berserker, no cuentan).
func _form_mesh_max(visual: Node) -> int:
	var best: int = 0
	for fname: String in ["RobotForm", "JetForm", "HeliForm"]:
		var f: Node = visual.get_node_or_null(fname)
		if f != null:
			best = maxi(best, _drawn_meshes(f))
	return best

func _drawn_meshes(n: Node) -> int:
	var c: int = 0
	for ch: Node in n.get_children():
		if ch is Node3D and not (ch as Node3D).visible and ch.name != "RobotForm" and ch.name != "JetForm" and ch.name != "HeliForm":
			continue
		if ch is MeshInstance3D:
			c += 1
		c += _drawn_meshes(ch)
	return c

func _light_count(n: Node) -> int:
	return n.find_children("*", "Light3D", true, false).size()

## Stats ligeros y ágiles, carga coherente, modelo procedural dentro del
## presupuesto de mallas de los chasis existentes y sin luces.
func _test_kage_identity() -> void:
	await _reset_gv3()
	var budget: int = 0
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01"]:
		budget = maxi(budget, _form_mesh_max(ChassisBuilder.build_visual(_chassis(id))))
	var kc := _chassis("kage_pyro")
	# Sin piezas montadas de pruebas anteriores (sumaban mallas: 24–28 según el orden).
	_clear_build(gv3.get_node("Build") as BuildManager)
	gv3.apply_chassis(kc)
	await _frames(5)
	var meshes: int = _form_mesh_max(gv3.visual)
	var lights: int = _light_count(gv3.visual)
	var st: Dictionary = (gv3.get_node("Build") as BuildManager).load_state()
	var gv := _chassis("gv3")
	var stats_ok: bool = gv3.walk_speed > float(gv.stats.get("walk_speed", 17.0)) and gv3.max_health < 1200.0 \
		and kc.base_mass < gv.base_mass and kc.base_mass > _chassis("sr5").base_mass \
		and is_equal_approx(float(st.mass_limit), 68.0) and is_equal_approx(float(st.en_capacity), 75.0) \
		and gv3.can_transform and kc.vehicle == ChassisData.Vehicle.KUNAI_GLIDER and kc.fusion_blade and kc.salvo_kind == ChassisData.SalvoKind.SHURIKENS
	var rig_ok: bool = gv3.get_pivot(&"Spine") != null and gv3.get_pivot(&"Elbow_L") != null \
		and (gv3.get_node("WeaponSystem") as WeaponSystem)._muzzles.has(&"Muzzle_Primary") \
		and gv3.visual.find_child("Saya", true, false) != null and gv3.visual.find_child("Scarf_A", true, false) != null
	var melee_ok: bool = _melee().data.special == MeleeData.Special.INFERNO_DASH and _melee().data.combo.size() == 5
	var in_hangar: bool = (main.get_node("HUD") as HUD)._chassis_list.any(func(c: ChassisData) -> bool: return c.id == &"kage_pyro")
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("Kage-Pyro: ligero y ágil (masa 33 t, límite 68, EN 75), jet sombra, modelo ≤ presupuesto de mallas por forma y sin luces, en el hangar",
		stats_ok and rig_ok and melee_ok and meshes <= budget and lights == 0 and in_hangar,
		"stats %s · rig %s · katana %s · mallas %d (máx. %d) · luces %d · hangar %s" % [stats_ok, rig_ok, melee_ok, meshes, budget, lights, in_hangar])

## Armadura de samurái (modelos de Blender): piezas cargadas, katana siempre en la mano derecha
## sin tocar el suelo, y plegado continuo (las hojas del ala son la misma malla en robot y caza).
func _test_kage_samurai() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	gv3.apply_chassis(_chassis("kage_pyro"))
	_clear_build(gv3.get_node("Build") as BuildManager)
	await _seconds(0.8)
	var v: Node3D = gv3.visual
	var slots: int = (v.get_meta(&"glb_slots") as PackedStringArray).size()
	var k := v.find_child("Katana", true, false) as Node3D
	var tip: float = (k.get_node("Tip") as Node3D).global_position.y - gv3.global_position.y if k != null else -9.0
	var held: bool = k != null and k.is_visible_in_tree() and k.get_parent() == gv3.get_pivot(&"Elbow_R") and _melee()._blade_root == k
	var edge := k.get_node("BladeEdge") as MeshInstance3D if k != null and k.has_node("BladeEdge") else k.find_child("BladeEdge", true, false) as MeshInstance3D
	var si: int = int(edge.get_meta(&"edge"))
	var calm: Material = edge.get_surface_override_material(si)
	_melee().set_fusion(true)
	var fused: bool = edge.get_surface_override_material(si) != calm
	_melee().set_fusion(false)
	fused = fused and edge.get_surface_override_material(si) == calm
	# Plegado: continuo al empezar, exacto al terminar y todo en su sitio al volver.
	var d := _chassis("kage_pyro")
	var w := ChassisBuilder.build_visual(d)
	var f := TransformFold.create(w, d.height, 3.0, d.vehicle)
	var frame := w.get_node("JetForm/Airframe") as Node3D
	var src := w.find_child("WingBlade_A_R", true, false) as Node3D
	var dst := frame.get_node("JetBlade_A_R") as Node3D
	var rest: Transform3D = dst.transform
	f.apply(0.0)
	var from: Transform3D = f._in_frame(src)
	f.apply(0.003)
	var start_ok: bool = dst.transform.origin.distance_to(from.origin) < 0.15 and not src.visible and dst.is_visible_in_tree() == src.get_parent().is_visible_in_tree()
	var mesh_ok: bool = (src.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_aabb().is_equal_approx((dst.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_aabb())
	f.apply(1.0)
	var end_ok: bool = dst.transform.is_equal_approx(rest) and not w.get_node("RobotForm").visible and w.get_node("JetForm").visible
	f.reset()
	# Sin brazos flotantes: el torso llega a la rótula del hombro (radio 0,36).
	var tb: AABB = (w.find_child("Model_torso", true, false).find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh.get_aabb()
	var joined: bool = tb.end.x > (w.find_child("Shoulder_R", true, false) as Node3D).position.x - 0.36 and -tb.position.x > (w.find_child("Shoulder_R", true, false) as Node3D).position.x - 0.36
	var reset_ok: bool = joined and src.visible and (w.find_child("Scarf_A", true, false) as Node3D).visible and not (w.get_node("TransformFire") as Node3D).visible
	w.free()
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	var own: bool = not _melee()._held and _melee()._blade_root != null
	_check("Kage-Pyro: armadura de Blender, katana encendida siempre en la mano (Fusión la aviva) y plegado continuo robot ↔ caza",
		slots >= 15 and held and tip > 0.1 and fused and start_ok and mesh_ok and end_ok and reset_ok and own,
		"piezas %d · katana %s · punta a %.2f m · fusión %s · inicio %s · misma malla %s · final %s · reposo %s · GV-3 con su espada %s" % [slots, held, tip, fused, start_ok, mesh_ok, end_ok, reset_ok, own])

func _shurikens() -> Array:
	return FX._root().get_children().filter(func(n: Node) -> bool: return n is Projectile and (n as Projectile).shape == "shuriken")

## Salva de shurikens: abanico recto sin blanco y ráfaga que converge con blanco.
func _test_kage_shurikens() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	gv3.apply_chassis(_chassis("kage_pyro"))
	_clear_build(gv3.get_node("Build") as BuildManager)   # piezas de pruebas anteriores alteran heat_mult
	await _frames(5)
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	w.heat = 0.0
	w._salvo_cd = 0.0
	var hud := main.get_node("HUD") as HUD
	if hud.is_picker_open():
		hud._close_picker()
	var fan: Array = []   # [velocidad, persigue, gira] de cada shuriken al nacer
	var grab := func(n: Node) -> void:
		if n is Projectile and (n as Projectile).shape == "shuriken":
			var pr := n as Projectile
			fan.append([pr.velocity, pr.homing_target != null, pr.spin > 0.0])
	FX._root().child_entered_tree.connect(grab)
	await _tap(IN.SALVO)
	await _seconds(0.3)
	FX._root().child_entered_tree.disconnect(grab)
	var spread_deg: float = 0.0
	for a: Array in fan:
		for b: Array in fan:
			var va: Vector3 = a[0]
			var vb: Vector3 = b[0]
			spread_deg = maxf(spread_deg, rad_to_deg(Vector3(va.x, 0, va.z).angle_to(Vector3(vb.x, 0, vb.z))))
	var fan_ok: bool = fan.size() == WeaponSystem.SHURIKEN_COUNT and spread_deg > 30.0 and w.heat >= WeaponSystem.SHURIKEN_HEAT * 0.8 \
		and fan.all(func(r: Array) -> bool: return not r[1] and r[2])
	var name_ok: bool = w.salvo_name() == "SHURIKEN" and w.salvo_label() == "SHURIKEN"
	await _seconds(2.4)
	# Con blanco fijado: persiguen y dañan.
	var e := _activate("Enemy_Static", Vector3(20.0, 0.0, 70.0))
	e.max_health = 5000.0
	e.health = 5000.0
	await _frames(3)
	await _tap(IN.LOCK_ON)
	await _frames(3)
	w.heat = 0.0
	w._salvo_cd = 0.0
	await _tap(IN.SALVO)
	await _seconds(0.25)
	var homing_ok: bool = not _shurikens().is_empty() and _shurikens().all(func(p: Projectile) -> bool: return p.homing_target == e)
	await _seconds(1.2)
	var hit_ok: bool = e.health < 5000.0
	if is_instance_valid(gv3.camera_rig.lock_target):
		await _tap(IN.LOCK_ON)
	_park(e)
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("Kage-Pyro: salva de shurikens (6 en abanico sin blanco, convergen y dañan con blanco, suben la Temperatura)",
		fan_ok and name_ok and homing_ok and hit_ok,
		"abanico %d (%.0f°) %s · nombre %s · persiguen %s · daño %s (vida %d)" % [fan.size(), spread_deg, fan_ok, name_ok, homing_ok, hit_ok, int(e.health)])

## Fusión ígnea: Transformar la enciende, más daño/alcance, sube la Temperatura
## y se apaga sola al sobrecalentarse.
func _test_kage_fusion() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	gv3.apply_chassis(_chassis("kage_pyro"))
	_clear_build(gv3.get_node("Build") as BuildManager)   # piezas de pruebas anteriores alteran heat_mult
	await _frames(5)
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	var m := _melee()
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 87.0))
	e.max_health = 9000.0
	e.health = 9000.0
	await _frames(3)
	# Daño de un corte sin fusión.
	await _tap(IN.MELEE)
	await _seconds(0.6)
	var d_off: float = 9000.0 - e.health
	await _seconds(0.5)
	# C (tercer modo) = fusión (sigue en robot).
	w.heat = 0.0
	await _tap(IN.GUARDIAN)
	await _frames(3)
	var on_ok: bool = m.fusion_active and gv3.mode == MechaController.Mode.ROBOT
	var reach_ok: bool = is_equal_approx(m.reach(m.data.combo[0]), m.data.combo[0].reach * m.melee_reach_mult * MeleeSystem.FUSION_REACH)
	var tc := _tc()
	tc._layout()
	var label_ok: bool = false
	for b: Dictionary in tc._buttons:
		if b.id == &"guardian":
			label_ok = String(b.label) == "FUSIÓN ON" and tc._button_visible(b)
	e.health = 9000.0
	await _tap(IN.MELEE)
	await _seconds(0.6)
	var d_on: float = 9000.0 - e.health
	var dmg_ok: bool = d_off > 0.0 and d_on >= d_off * 1.3
	var heat_ok: bool = w.heat > 0.0
	# Sobrecalentar: se apaga y no vuelve a encender hasta enfriar.
	w.add_heat(100.0)
	await _frames(3)
	var off_ok: bool = not m.fusion_active
	await _tap(IN.GUARDIAN)
	await _frames(3)
	var blocked_ok: bool = not m.fusion_active
	var stats := main.find_child("MatchStats", true, false) as MatchStats
	var stats_ok: bool = stats != null and float(stats.abilities.get("fusion_usos", 0.0)) >= 1.0 and float(stats.abilities.get("fusion_s", 0.0)) > 0.0
	_park(e)
	w.heat = 0.0
	w.overheated = false
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("Kage-Pyro: fusión ígnea con C (×daño y alcance, sube Temperatura, se apaga al sobrecalentar) y métricas",
		on_ok and reach_ok and label_ok and dmg_ok and heat_ok and off_ok and blocked_ok and stats_ok,
		"encendida %s · alcance %s · botón %s · daño %d → %d · calor %s · se apaga %s · bloqueada %s · métricas %s" % [on_ok, reach_ok, label_ok, int(d_off), int(d_on), heat_ok, off_ok, blocked_ok, stats_ok])

## Infierno ninja: asalto con rastro de fuego (MultiMesh + cinta) que quema a
## quien lo pisa, cuesta energía/Temperatura y caduca.
func _test_kage_inferno() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	gv3.apply_chassis(_chassis("kage_pyro"))
	_clear_build(gv3.get_node("Build") as BuildManager)   # piezas de pruebas anteriores alteran heat_mult
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	await _frames(5)
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	w.heat = 0.0
	gv3.energy = gv3.max_energy
	var en0: float = gv3.energy
	var stats := main.find_child("MatchStats", true, false) as MatchStats
	var burn0: float = float(stats.abilities.get("quemadura_dano", 0.0)) if stats != null else 0.0
	await _tap(IN.SPECIAL)
	await _frames(3)
	var cost_ok: bool = gv3.energy < en0 - 15.0 and w.heat >= MeleeSystem.INFERNO_HEAT * 0.8
	await _seconds(0.2)
	var st_ok: bool = gv3.state_machine.current_name() == &"MeleeAttack"
	var ribbon_ok: bool = FXRibbons.instance().owned_count(_melee()) >= 1
	await _seconds(0.5)
	var trail := FireTrail.for_mecha(gv3)
	var segs: int = trail.segment_count()
	var one_dc: bool = trail.find_children("*", "MultiMeshInstance3D", true, false).size() == 1 and _light_count(trail) == 0
	# Un zombi sobre el rastro recibe quemaduras.
	var mid: Vector3 = trail._segments[segs / 2].pos if segs > 0 else gv3.global_position
	var z: Zombie = await _spawn_zombie("brute", Vector3(mid.x, 0.0, mid.z))
	z.health = 5000.0
	z.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(1)
	z.process_mode = Node.PROCESS_MODE_INHERIT
	var zhp: float = z.health
	await _seconds(0.8)
	var burned: bool = z.health < zhp
	var burn_stat: bool = stats != null and float(stats.abilities.get("quemadura_dano", 0.0)) > burn0 and float(stats.abilities.get("infierno_usos", 0.0)) >= 1.0
	z.queue_free()
	await _seconds(FireTrail.LIFETIME)
	var expired: bool = trail.segment_count() == 0
	gv3.apply_chassis(_chassis("gv3"))
	w.heat = 0.0
	await _frames(3)
	_check("Kage-Pyro: Infierno ninja deja un rastro de fuego (1 llamada de dibujo, cinta) que quema, cuesta energía/Temperatura y caduca",
		st_ok and ribbon_ok and segs >= 4 and cost_ok and one_dc and burned and burn_stat and expired,
		"asalto %s · cinta %s · segmentos %d · coste %s · 1 MultiMesh %s · quema %s · métricas %s · caduca %s" % [st_ok, ribbon_ok, segs, cost_ok, one_dc, burned, burn_stat, expired])


# =====================================================================
# Chasis M-9 Valkyr
# =====================================================================
func _m9() -> void:
	gv3.apply_chassis(_chassis("m9_valkyr"))
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	_clear_build(gv3.get_node("Build") as BuildManager)
	await _frames(5)

## Pesado-táctico: carga coherente, rig y armas en su sitio, marca de unidad,
## sin luces y dentro del presupuesto de mallas; el hangar con 7 cartas cabe.
func _test_m9_identity() -> void:
	await _reset_gv3()
	var budget: int = 0
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01"]:
		budget = maxi(budget, _form_mesh_max(ChassisBuilder.build_visual(_chassis(id))))
	var mc := _chassis("m9_valkyr")
	await _m9()
	var st: Dictionary = (gv3.get_node("Build") as BuildManager).load_state()
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	var load_ok: bool = is_equal_approx(float(st.mass), 58.0) and is_equal_approx(float(st.mass_limit), 100.0) \
		and is_equal_approx(float(st.en_capacity), 85.0) and mc.base_mass > _chassis("gv3").base_mass and mc.base_mass < _chassis("titan_v").base_mass
	var rig_ok: bool = w._muzzles.has(&"Muzzle_Primary") and w._muzzles.has(&"Muzzle_PrimaryB") and w._muzzles.has(&"Muzzle_Secondary") \
		and w._spinners.size() == 2 and gv3.visual.find_child("MissilePod", true, false) != null \
		and gv3.visual.find_child("HeliRotor", true, false) != null and gv3.visual.find_child("Wheel_FL", true, false) != null
	var mark := gv3.visual.find_child("UnitMark_R", true, false) as Label3D
	var mark_ok: bool = mark != null and mark.text.contains("VALKYR")
	var meshes: int = _form_mesh_max(gv3.visual)
	var lights: int = _light_count(gv3.visual)
	var blades_ok: bool = _melee().data.dual_wield and _melee().data.special == MeleeData.Special.BERSERKER
	var hud := main.get_node("HUD") as HUD
	hud._open_hangar()
	await _frames(3)
	var n: int = hud._picker_cards.get_child_count()
	var cw: float = (hud._picker_cards.get_child(0) as Control).custom_minimum_size.x
	var fits: bool = n == 7 and cw * n + 16.0 * (n - 1) <= 1860.0
	hud._close_picker()
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("M-9 Valkyr: pesado-táctico (58 t / 100 / EN 85), miniguns dobles, artillería, misiles, rotor y ruedas, marca M-9, sin luces, hangar de 7 cartas",
		load_ok and rig_ok and mark_ok and blades_ok and meshes <= budget and lights == 0 and fits,
		"carga %s · rig %s · marca %s · cuchillas %s · mallas %d (máx. %d) · luces %d · hangar %d cartas de %.0f px %s" % [load_ok, rig_ok, mark_ok, blades_ok, meshes, budget, lights, n, cw, fits])

## Robot → jeep (terrestre, ruedas) → robot → helicóptero (rotor desplegado que
## gira y vuela) → robot; métricas de uso de modos por chasis.
func _test_m9_forms() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	await _m9()
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.15)
	var jeep_ok: bool = gv3.mode == MechaController.Mode.JET and gv3.state_machine.current_name() == &"VehicleMode" \
		and not gv3.vehicle_flies() and gv3._wheels.size() == 4
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(1.4)
	var jeep_speed: float = gv3.horizontal_speed()
	Input.action_release(IN.MOVE_FORWARD)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.3)
	var robot_ok: bool = gv3.mode == MechaController.Mode.ROBOT
	var folded_first: bool = not gv3.is_rotor_deployed()
	await _tap(IN.GUARDIAN)
	await _seconds(gv3.transform_duration + 0.15)
	var heli_ok: bool = gv3.mode == MechaController.Mode.GUARDIAN and gv3.state_machine.current_name() == &"FlightMode" and gv3.is_rotor_deployed()
	var rotor := gv3.visual.find_child("HeliRotor", true, false) as Node3D
	var r0: float = rotor.rotation.y
	Input.action_press(IN.JUMP_ASCEND)
	await _seconds(0.8)
	Input.action_release(IN.JUMP_ASCEND)
	var spinning: bool = absf(angle_difference(r0, rotor.rotation.y)) > 0.05 or gv3._rotor_spin > 10.0
	var alt: float = gv3.global_position.y
	var tc := _tc()
	tc._layout()
	var label_ok: bool = false
	for b: Dictionary in tc._buttons:
		if b.id == &"guardian":
			label_ok = String(b.label) == "HELI"
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.3)
	var back_ok: bool = gv3.mode == MechaController.Mode.ROBOT
	await _seconds(1.5)
	var folded_again: bool = not gv3.is_rotor_deployed()
	var stats := main.find_child("MatchStats", true, false) as MatchStats
	var forms: Dictionary = stats.form_by_chassis.get("m9_valkyr", {}) if stats != null else {}
	var stats_ok: bool = float(forms.get("vehiculo", 0.0)) > 0.5 and float(forms.get("guardian", 0.0)) > 0.5 \
		and stats.to_dict().has("forma_por_chasis_s")
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("M-9 Valkyr: robot ↔ jeep (4 ruedas, más rápido) ↔ helicóptero (rotor desplegado que gira, vuela) y métricas por modo",
		jeep_ok and jeep_speed > float(_chassis("m9_valkyr").stats.walk_speed) and robot_ok and folded_first and heli_ok and spinning and alt > 4.0 and label_ok and back_ok and folded_again and stats_ok,
		"jeep %s (%.1f m/s) · robot %s · rotor plegado %s · heli %s · gira %s · altura %.1f · botón %s · vuelve %s/%s · métricas %s" % [jeep_ok, jeep_speed, robot_ok, folded_first, heli_ok, spinning, alt, label_ok, back_ok, folded_again, stats_ok])

## Miniguns alternas (ambos brazos, giran, poco calor por disparo), artillería con
## retroceso largo que vuelve amortiguado y salva de 10 misiles desde la caja.
func _test_m9_weapons() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	await _m9()
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	w.heat = 0.0
	w.overheated = false
	var fired_b: Array[bool] = [false, false]
	var max_spin: float = 0.0
	Input.action_press(IN.FIRE_PRIMARY)
	for i: int in 20:
		await _frames(1)
		fired_b[1 if w._primary_b else 0] = true
		max_spin = maxf(max_spin, w.minigun_spin())
	Input.action_release(IN.FIRE_PRIMARY)
	var both_arms: bool = fired_b[0] and fired_b[1] and absf(w.recoil_offset(&"Muzzle_PrimaryB")) > 0.0 or (fired_b[0] and fired_b[1])
	var heat_per: float = w.primary_heat_per_shot
	var mini_ok: bool = both_arms and max_spin > 10.0 and heat_per < 3.0 and is_equal_approx(w.primary_rate_robot, 16.0)
	await _seconds(1.0)
	# Artillería
	w.heat = 0.0
	w._secondary_cd = 0.0
	var peak: float = 0.0
	await _tap(IN.FIRE_SECONDARY)
	for i: int in 30:
		await _frames(1)
		peak = maxf(peak, w.recoil_offset(&"Muzzle_Secondary"))
	await _seconds(2.0)
	var settled: bool = absf(w.recoil_offset(&"Muzzle_Secondary")) < 0.1
	var art_ok: bool = peak > float(WeaponSystem.RECOIL.secondary.dist) and settled
	# Salva desde la caja del hombro
	await _seconds(0.5)
	w.heat = 0.0
	w._salvo_cd = 0.0
	var pod := gv3.visual.find_child("SalvoOrigin", true, false) as Node3D
	var spawned: Array = []
	var grab := func(n: Node) -> void:
		if n is Projectile:
			spawned.append(n)
	FX._root().child_entered_tree.connect(grab)
	var count: Array[int] = [0]
	var cb := func(c: int) -> void: count[0] = c
	w.salvo_fired.connect(cb)
	await _tap(IN.SALVO)
	await _seconds(0.8)
	FX._root().child_entered_tree.disconnect(grab)
	w.salvo_fired.disconnect(cb)
	var origins: Array[float] = []
	for pr: Variant in spawned:
		if is_instance_valid(pr) and (pr as Projectile).homing_target != null:
			origins.append((pr as Projectile).origin.distance_to(pod.global_position))
	var from_pod: bool = origins.size() >= 5 and origins.all(func(d: float) -> bool: return d < 3.0)
	var salvo_ok: bool = count[0] == 10 and from_pod
	await _seconds(3.0)
	gv3.apply_chassis(_chassis("gv3"))
	w.heat = 0.0
	await _frames(3)
	_check("M-9 Valkyr: miniguns alternas en ambos brazos (giran, poco calor), artillería con retroceso largo amortiguado y 10 misiles desde la caja",
		mini_ok and art_ok and salvo_ok,
		"miniguns %s (giro %.0f, calor/disparo %.1f) · artillería pico %.2f m vuelve %s · salva %d desde la caja %s" % [mini_ok, max_spin, heat_per, peak, settled, count[0], from_pod])

## Berserker: más velocidad de ataque, empuje y daño, escapes visibles y calor;
## al terminar, contrapeso (calor extra y más lento unos segundos).
func _test_m9_berserker() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	await _m9()
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	var m := _melee()
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 87.0))
	e.max_health = 20000.0
	e.health = 20000.0
	await _frames(3)
	await _tap(IN.MELEE)
	await _seconds(0.6)
	var d_off: float = 20000.0 - e.health
	await _seconds(0.6)
	w.heat = 0.0
	gv3.energy = gv3.max_energy
	await _tap(IN.SPECIAL)
	await _frames(4)
	var vents: Array = gv3.visual.find_children("BerserkVent_*", "Node3D", true, false)
	var on_ok: bool = m.is_berserk() and is_equal_approx(m.attack_speed(), MeleeSystem.BERSERK_SPEED) \
		and not vents.is_empty() and vents.all(func(v: Node3D) -> bool: return v.visible) and w.heat >= MeleeSystem.BERSERK_HEAT_START * 0.8
	await _seconds(0.8)
	e.global_position = Vector3(-80.0, 0.0, 87.0)   # el giro térmico lo empuja: se recoloca
	e.velocity = Vector3.ZERO
	gv3.global_position = Vector3(-80.0, 0.0, 95.0)
	gv3.velocity = Vector3.ZERO
	await _frames(2)
	e.health = 20000.0
	await _tap(IN.MELEE)
	await _seconds(0.5)
	var d_on: float = 20000.0 - e.health
	var dmg_ok: bool = d_off > 0.0 and d_on >= d_off * 1.1
	var hud := main.get_node("HUD") as HUD
	hud._refresh_special()
	var hud_ok: bool = hud._special_label.text.begins_with("BERSERKER · ACTIVO")
	# Forzar el final: contrapeso.
	var heat_before: float = w.heat
	m.berserk_time = 0.02
	await _frames(3)
	var cool_ok: bool = not m.is_berserk() and m.berserk_cooldown > 0.0 and is_equal_approx(gv3.move_speed_multiplier, MeleeSystem.BERSERK_COOL_SPEED) \
		and w.heat >= minf(heat_before + MeleeSystem.BERSERK_COOL_HEAT * 0.8, 100.0) and vents.all(func(v: Node3D) -> bool: return not v.visible)
	await _seconds(MeleeSystem.BERSERK_COOL_TIME + 0.2)
	var recovered: bool = is_equal_approx(gv3.move_speed_multiplier, 1.0)
	var stats := main.find_child("MatchStats", true, false) as MatchStats
	var stats_ok: bool = stats != null and float(stats.abilities.get("berserker_usos", 0.0)) >= 1.0 and float(stats.abilities.get("golpes_berserker", 0.0)) >= 1.0
	_park(e)
	w.heat = 0.0
	w.overheated = false
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("M-9 Valkyr: Modo Berserker (×velocidad y daño, escapes y calor), contrapeso al terminar (calor y lentitud) y métricas",
		on_ok and dmg_ok and hud_ok and cool_ok and recovered and stats_ok,
		"activo %s · daño %d → %d · HUD %s · contrapeso %s · recupera %s · métricas %s" % [on_ok, int(d_off), int(d_on), hud_ok, cool_ok, recovered, stats_ok])


# =====================================================================
# Etapa 4.6 · Hangar estilo Gundam Breaker 4
# =====================================================================
func _hs() -> HangarScreen:
	return (main.get_node("HUD") as HUD).hangar_screen

## Lista, visor, formas, ficha y botón ELEGIR sin solapes ni fuera de pantalla.
func _test_hangar_layout() -> void:
	var hs := _hs()
	var problems: Array = []
	for sz: Vector2 in [Vector2(2340, 1080), Vector2(2400, 1080), Vector2(1920, 1440), Vector2(1920, 1080)]:
		for pr: Array in hs.layout_problems(sz):
			problems.append([sz, pr])
	hs._layout()
	_check("Hangar GB4: lista, visor 3D, formas y ficha sin solapes en 19,5:9, 20:9, tablet y 16:9",
		problems.is_empty(), "problemas %s" % [problems])

## Al inicio: se abre sin pausar, muestra el modelo 3D de cada mecha y sus formas,
## la ficha con peso/EN con tus piezas y habilidades; ELEGIR → carga → chasis
## aplicado, visor destruido y la horda empieza.
func _test_hangar_start_flow() -> void:
	await _reset_gv3()
	var hud := main.get_node("HUD") as HUD
	var d := main.get_node("WaveDirector") as WaveDirector
	var hs := _hs()
	if hud.is_picker_open():
		hud._close_picker()
	d.phase = WaveDirector.Phase.IDLE
	var first_done: bool = hud._first_hangar_done
	hud._first_hangar_done = false
	hud.open_hangar_screen()
	await _frames(3)
	var open_ok: bool = hs.is_open() and hs.viewer_alive() and not get_tree().paused and hs._rows.size() == hud._chassis_list.size() \
		and hud.is_picker_open() and not hs.can_cancel
	# Teclado / mando: ui_down cambia de mecha.
	var sel0: int = hs.selected
	Input.action_press(&"ui_down")
	await _frames(2)
	Input.action_release(&"ui_down")
	await _frames(1)
	var nav_ok: bool = hs.selected == wrapi(sel0 + 1, 0, hs.chassis_list.size())
	# Modelo y formas.
	var ki: int = hs.chassis_list.find(_chassis_in(hs, &"kage_pyro"))
	hs._select(ki)
	await _frames(2)
	var kage_model: bool = is_instance_valid(hs.preview_model()) and hs.preview_model().find_child("Saya", true, false) != null
	hs._set_form(HangarScreen.Form.VEHICLE)   # el Kage muestra su planeador kunai
	var kjf := hs.preview_model().get_node_or_null("JetForm") as Node3D
	var no_vehicle_ok: bool = hs.current_form() == HangarScreen.Form.VEHICLE and kjf != null and kjf.visible \
		and kjf.find_child("ScarfWing_L", true, false) != null
	hs._set_form(HangarScreen.Form.THIRD)   # sin tercera forma → sigue en vehículo
	no_vehicle_ok = no_vehicle_ok and hs.current_form() == HangarScreen.Form.VEHICLE
	var mi: int = hs.chassis_list.find(_chassis_in(hs, &"m9_valkyr"))
	hs._select(mi)
	hs._set_form(HangarScreen.Form.THIRD)
	await _frames(2)
	var rotor := hs.preview_model().find_child("HeliRotor", true, false) as Node3D
	var hform := hs.preview_model().get_node_or_null("HeliForm") as Node3D
	var heli_ok: bool = hs.current_form() == HangarScreen.Form.THIRD and rotor != null and rotor.is_visible_in_tree() \
		and hform != null and hform.visible and not (hs.preview_model().get_node("RobotForm") as Node3D).visible
	hs._set_form(HangarScreen.Form.VEHICLE)
	await _frames(1)
	var jf := hs.preview_model().get_node_or_null("JetForm") as Node3D
	var jeep_ok: bool = jf != null and jf.visible
	# Girar arrastrando.
	var y0: float = hs.preview_yaw()
	hs._on_view_input(_mouse_button(true))
	hs._on_view_input(_mouse_motion(Vector2(120, 0)))
	hs._on_view_input(_mouse_button(false))
	var rot_ok: bool = absf(hs.preview_yaw() - y0) > 1.0
	# Ficha: peso con TUS piezas (LoadModel) y habilidades.
	var c: ChassisData = hs.selected_chassis()
	var st: Dictionary = hs.load_state_for(c)
	var expect: Dictionary = LoadModel.compute(c, (gv3.get_node("Build") as BuildManager).equipped.values())
	var text: String = ""
	for n: Node in hs._info_box.get_children():
		if n is Label:
			text += (n as Label).text + "\n"
	var info_ok: bool = is_equal_approx(float(st.mass), float(expect.mass)) and text.contains("Con tus piezas") \
		and text.contains("MODO BERSERKER") and text.contains("HELICÓPTERO") and text.contains("Miniguns")
	# PAUSA no se abre encima del hangar.
	var pm := main.get_node("PauseMenu") as PauseMenu
	await _tap(IN.PAUSE)
	await _frames(2)
	var no_pause: bool = not pm.is_open()
	# ELEGIR → pantalla de carga → chasis aplicado, visor liberado, horda en marcha.
	hs.confirm()
	await _frames(2)
	var loading_ok: bool = hs.is_loading() and hs._loading.visible and hs._loading_label.text.contains("M-9 VALKYR")
	await _seconds(HangarScreen.LOAD_TIME + 0.3)
	var applied: bool = gv3.chassis.id == &"m9_valkyr" and not hs.is_open() and not hs.viewer_alive() \
		and hs.find_children("*", "SubViewport", true, false).is_empty() and d.is_running()
	d.phase = WaveDirector.Phase.IDLE
	hud._first_hangar_done = first_done or true
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("Hangar GB4 (inicio): modelo 3D y formas (jeep/helicóptero), giro, ficha con peso de tus piezas y habilidades, carga y visor liberado",
		open_ok and nav_ok and kage_model and no_vehicle_ok and heli_ok and jeep_ok and rot_ok and info_ok and no_pause and loading_ok and applied,
		"abre %s · mando %s · modelo %s · planeador %s · heli %s · jeep %s · giro %s · ficha %s · sin pausa encima %s · carga %s · aplicado/liberado %s" % [open_ok, nav_ok, kage_model, no_vehicle_ok, heli_ok, jeep_ok, rot_ok, info_ok, no_pause, loading_ok, applied])

func _chassis_in(hs: HangarScreen, id: StringName) -> ChassisData:
	for c: ChassisData in hs.chassis_list:
		if c.id == id:
			return c
	return null

func _mouse_button(pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	return e

func _mouse_motion(rel: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.relative = rel
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	return e

## Entre oleadas: pausa el árbol (temporizador de la oleada y métricas congelados),
## se puede volver sin elegir, y al elegir se conservan las piezas y se reanuda.
func _test_hangar_between_waves() -> void:
	await _reset_gv3()
	var hud := main.get_node("HUD") as HUD
	var d := main.get_node("WaveDirector") as WaveDirector
	var hs := _hs()
	var stats := main.find_child("MatchStats", true, false) as MatchStats
	if hud.is_picker_open():
		hud._close_picker()
	hud._first_hangar_done = true
	d.start()
	await _frames(5)
	var t0: float = d.time_left()
	var play0: float = stats.play_time
	var build := gv3.get_node("Build") as BuildManager
	_clear_build(build)
	build.equip(load("res://data/parts/head_commander.tres") as PartData)
	var parts0: int = build.equipped.size()
	hud.open_hangar_screen()
	await _frames(30)
	var paused_ok: bool = hs.is_open() and get_tree().paused and hs.can_cancel and is_equal_approx(d.time_left(), t0) \
		and is_equal_approx(stats.play_time, play0)
	# Volver sin elegir.
	hs.close()
	await _frames(3)
	var back_ok: bool = not hs.is_open() and not get_tree().paused and not hs.viewer_alive() and gv3.chassis.id == &"gv3" and d.is_running()
	# Elegir otro: se aplica, se conservan piezas y se reanuda.
	hud.open_hangar_screen()
	await _frames(3)
	hs._select(hs.chassis_list.find(_chassis_in(hs, &"kage_pyro")))
	hs.confirm()
	for i: int in 600:
		await get_tree().process_frame
		if not hs.is_open():
			break
	var chosen_ok: bool = gv3.chassis.id == &"kage_pyro" and not get_tree().paused and build.equipped.size() == parts0 and d.is_running()
	d.phase = WaveDirector.Phase.IDLE
	_clear_build(build)
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("Hangar GB4 (entre oleadas): pausa con temporizador y métricas congelados, volver sin elegir, elegir conserva piezas y reanuda",
		paused_ok and back_ok and chosen_ok,
		"pausa/congelado %s (temporizador %.2f s) · volver %s · elegir %s (chasis %s, piezas %d→%d, pausa %s)" % [paused_ok, t0, back_ok, chosen_ok, gv3.chassis.id, parts0, build.equipped.size(), get_tree().paused])

## Pausa → "Cambiar robot" en plena oleada: se detiene, el nuevo robot hereda el desgaste
## (vida, energía, zonas y recarga) y la horda sigue donde estaba.
func _test_swap_mid_wave() -> void:
	await _reset_gv3()
	var hud := main.get_node("HUD") as HUD
	var pm := main.find_child("PauseMenu", true, false) as PauseMenu
	var d := main.get_node("WaveDirector") as WaveDirector
	var hs := _hs()
	if hud.is_picker_open():
		hud._close_picker()
	hud._first_hangar_done = true
	d.first_delay = 0.1
	d.start()
	for i: int in 600:
		if d.alive_count() > 0 and d.phase != WaveDirector.Phase.INTERMISSION:
			break
		await get_tree().physics_frame
	var fighting: bool = d.alive_count() > 0
	gv3.complete_transform(MechaController.Mode.JET)
	await _frames(2)
	pm.open()
	var label_ok: bool = not pm._hangar_btn.disabled and pm._hangar_btn.text == "Cambiar robot"
	gv3.health = gv3.max_health * 0.4
	gv3.energy = gv3.max_energy * 0.5
	gv3.zones._ratio = 0.4
	gv3.zones.level[ZoneDamage.ARM_L] = 1.0
	(gv3.get_node("MeleeSystem") as MeleeSystem).special_cooldown = 5.0
	var wave: int = d.wave
	pm._hangar_btn.pressed.emit()
	await _frames(3)
	var frozen: bool = hs.is_open() and get_tree().paused and hs.can_cancel and not pm.is_open()
	hs._select(hs.chassis_list.find(_chassis_in(hs, &"kage_pyro")))
	var want: StringName = hs.selected_chassis().id
	hs.confirm()
	for i: int in 600:
		await get_tree().process_frame
		if not hs.is_open():
			break
	var hp: float = gv3.health / gv3.max_health
	var kept: bool = hp > 0.3 and hp < 0.45 and gv3.zones.is_broken(ZoneDamage.ARM_L) \
		and (gv3.get_node("MeleeSystem") as MeleeSystem).special_cooldown > 3.0
	var swapped: bool = gv3.chassis.id == want and gv3.mode == MechaController.Mode.ROBOT and not get_tree().paused
	var wave_ok: bool = d.is_running() and d.wave == wave and d.phase != WaveDirector.Phase.INTERMISSION
	# Destruido no se puede cambiar.
	gv3.alive = false
	pm._refresh()
	var dead_ok: bool = pm._hangar_btn.disabled
	gv3.alive = true
	d.restart_wave()
	d.phase = WaveDirector.Phase.IDLE
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("Pausa · Cambiar robot en plena oleada: congela, hereda vida, zonas y recarga, y la oleada continúa",
		fighting and label_ok and frozen and kept and swapped and wave_ok and dead_ok,
		"horda %s · botón %s · congela %s · desgaste %s (vida %.2f) · cambia %s (%s) · oleada %s · destruido bloquea %s" % [
			fighting, label_ok, frozen, kept, hp, swapped, want, wave_ok, dead_ok])

# =====================================================================
# Etapa 4.7 · Planeador kunai (Kage-Pyro) y helicóptero real (M-9)
# =====================================================================
## Q = planeador (vuela, rápido, alas que ondulan), C no transforma ahí, y la
## picada de shurikens baja hacia la mira soltando abanicos y remonta sola.
func _test_kage_glider() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	gv3.apply_chassis(_chassis("kage_pyro"))
	_clear_build(gv3.get_node("Build") as BuildManager)   # piezas de pruebas anteriores alteran heat_mult
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	await _frames(5)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.2)
	var fly_ok: bool = gv3.mode == MechaController.Mode.JET and gv3.vehicle_flies() and gv3.state_machine.current_name() == &"FlightMode" \
		and gv3.jet_form.visible and not gv3.robot_form.visible
	var wing := gv3.visual.find_child("ScarfWing_L", true, false) as Node3D
	# La onda va con el reloj real: dos instantes sueltos pueden caer en la misma fase. Se mide el recorrido.
	var w_min: float = INF
	var w_max: float = -INF
	Input.action_press(IN.MOVE_FORWARD)
	for i: int in 90:
		await _frames(1)
		w_min = minf(w_min, wing.rotation.z)
		w_max = maxf(w_max, wing.rotation.z)
	var speed: float = gv3.horizontal_speed()
	Input.action_release(IN.MOVE_FORWARD)
	var wave_ok: bool = w_max - w_min > 0.05
	var fast_ok: bool = speed > gv3.walk_speed * 1.5
	# C en el planeador no hace nada (la fusión es del robot).
	await _tap(IN.GUARDIAN)
	await _frames(3)
	var c_ok: bool = gv3.mode == MechaController.Mode.JET and not _melee().fusion_active
	# Picada de shurikens desde altura.
	gv3.global_position.y = 30.0
	gv3.velocity = Vector3.ZERO
	gv3.energy = gv3.max_energy
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	w.heat = 0.0
	var ab := gv3.get_node("VehicleAbility") as VehicleAbility
	ab.cooldown = 0.0
	var shots: Array[int] = [0]
	var cb := func(n: int) -> void: shots[0] += n
	ab.dive_shurikens.connect(cb)
	var y0: float = gv3.global_position.y
	await _tap(IN.SPECIAL)
	await _seconds(0.35)
	var diving: bool = ab.is_active() and gv3.global_position.y < y0 - 3.0
	var heat_ok: bool = w.heat >= VehicleAbility.DIVE_HEAT * 0.7
	await _seconds(VehicleAbility.DIVE_TIME)
	ab.dive_shurikens.disconnect(cb)
	var pulled_up: bool = not ab.is_active() and gv3.global_position.y > 3.0
	var stats := main.find_child("MatchStats", true, false) as MatchStats
	var stats_ok: bool = stats != null and float(stats.abilities.get("picadas", 0.0)) >= 1.0 and float(stats.abilities.get("shurikens_picada", 0.0)) >= 6.0
	var dive_ok: bool = diving and shots[0] >= 6 and heat_ok and pulled_up and stats_ok
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.4)
	var back_ok: bool = gv3.mode == MechaController.Mode.ROBOT
	gv3.apply_chassis(_chassis("gv3"))
	w.heat = 0.0
	await _frames(3)
	_check("Kage-Pyro: jet sombra supersónico (Q, vuela rápido, cintas de bufanda que ondean), C sin efecto en vuelo y picada de shurikens que remonta",
		fly_ok and fast_ok and wave_ok and c_ok and dive_ok and back_ok,
		"vuela %s · velocidad %.1f m/s %s · alas %s · C %s · picada %s (baja %s, shurikens %d, calor %s, remonta %s, métricas %s) · vuelve %s" % [fly_ok, speed, fast_ok, wave_ok, c_ok, dive_ok, diving, shots[0], heat_ok, pulled_up, stats_ok, back_ok])

## El helicóptero del M-9 es una forma propia (no el robot con hélices): se ve el
## modelo de helicóptero, dispara desde las alas, sin espadas, y vuelve a robot.
func _test_m9_heli_form() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	await _m9()
	await _tap(IN.GUARDIAN)
	await _seconds(gv3.transform_duration * 0.5)
	var mid_ok: bool = gv3.heli_form.visible   # durante la transformación ya aparece
	await _seconds(gv3.transform_duration * 0.5 + 0.2)
	var form_ok: bool = gv3.mode == MechaController.Mode.GUARDIAN and gv3.is_heli_form() and gv3.heli_form.visible \
		and not gv3.robot_form.visible and gv3.is_rotor_deployed()
	# Sin espadas en helicóptero.
	await _tap(IN.MELEE)
	await _frames(4)
	var no_melee: bool = gv3.state_machine.current_name() != &"MeleeAttack"
	# Armas desde las alas del helicóptero.
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	w.heat = 0.0
	Input.action_press(IN.FIRE_PRIMARY)
	await _frames(6)
	Input.action_release(IN.FIRE_PRIMARY)
	var heli_guns: bool = String(w._primary_slot()).begins_with("HeliMuzzle")
	w._secondary_cd = 0.0
	var peak: float = 0.0
	await _tap(IN.FIRE_SECONDARY)
	for i: int in 12:
		await _frames(1)
		peak = maxf(peak, w.recoil_offset(&"HeliMuzzle_Cannon"))
	var origin_ok: bool = w._salvo_origin() != null and w._salvo_origin().name == "HeliSalvoOrigin"
	var tc := _tc()
	tc._layout()
	var touch_ok: bool = true
	for b: Dictionary in tc._buttons:
		if b.id == &"melee" or b.id == &"heavy" or b.id == &"special":
			touch_ok = touch_ok and not tc._button_visible(b)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.4)
	var back_ok: bool = gv3.mode == MechaController.Mode.ROBOT and gv3.robot_form.visible and not gv3.heli_form.visible
	gv3.apply_chassis(_chassis("gv3"))
	w.heat = 0.0
	await _frames(3)
	_check("M-9 Valkyr: se transforma en helicóptero real (modelo propio con rotor), dispara desde las alas, sin espadas y vuelve a robot",
		mid_ok and form_ok and no_melee and heli_guns and peak > 0.1 and origin_ok and touch_ok and back_ok,
		"aparece en la transformación %s · forma %s · sin espadas %s · miniguns de ala %s · artillería %.2f · misiles del ala %s · táctil %s · vuelve %s" % [mid_ok, form_ok, no_melee, heli_guns, peak, origin_ok, touch_ok, back_ok])
# =====================================================================
# Salto visual · Fase A
# =====================================================================
## Huella de la arena de 480 m (27-12-2026; la original de 240 m tenía 70): colisiones + marcadores
## con sus capas, posiciones, giros y tamaños. La decoración nueva no puede tocar nada de esto.
const ARENA_FINGERPRINT: String = "268:9da3c53633a182734d9ff8c54c91ba11"

func _arena() -> Node3D:
	return main.get_node("Arena") as Node3D

static func _arena_fingerprint(arena: Node) -> String:
	var lines: PackedStringArray = []
	for b: Node in arena.find_children("*", "CollisionObject3D", true, false):
		var co := b as CollisionObject3D
		var t: Transform3D = co.global_transform
		var line := "%s|%d|%d|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f" % [arena.get_path_to(co), co.collision_layer, co.collision_mask, t.origin.x, t.origin.y, t.origin.z, t.basis.get_euler().x, t.basis.get_euler().y, t.basis.get_euler().z]
		for cs: Node in co.get_children():
			if cs is CollisionShape3D and (cs as CollisionShape3D).shape is BoxShape3D:
				var sz: Vector3 = ((cs as CollisionShape3D).shape as BoxShape3D).size
				line += "|%.2f,%.2f,%.2f" % [sz.x, sz.y, sz.z]
		lines.append(line)
	for m: Node in arena.find_children("*", "Marker3D", true, false):
		var p: Vector3 = (m as Marker3D).global_position
		lines.append("%s|%.2f,%.2f,%.2f" % [arena.get_path_to(m), p.x, p.y, p.z])
	lines.sort()
	return "%d:%s" % [lines.size(), "\n".join(lines).md5_text()]

## Colisiones (capa 1), puntos de aparición y patrullas idénticos a la arena anterior,
## y ningún cuerpo físico dentro de la decoración.
func _test_arena_collision_unchanged() -> void:
	var arena := _arena()
	var fp: String = _arena_fingerprint(arena)
	var decor: Node = arena.get_node("Decor")
	var decor_bodies: int = decor.find_children("*", "CollisionObject3D", true, false).size()
	_check("Visual: colisiones y spawns sin cambios", fp == ARENA_FINGERPRINT and decor_bodies == 0,
		"huella %s (esperada %s), cuerpos en Decor %d" % [fp, ARENA_FINGERPRINT, decor_bodies])

## Cada familia industrial = 1 nodo con 1 superficie (1 llamada de dibujo); ≤ 3 con
## sombra; 8 familias = tope de +12 llamadas (8 + sombras de 2 familias grandes).
func _test_arena_industrial_budget() -> void:
	var ind: Node = _arena().get_node("Decor/Industrial")
	var names: PackedStringArray = []
	var multi_surface: PackedStringArray = []
	var shadow_casters: int = 0
	var instances: int = 0
	for c: Node in ind.get_children():
		names.append(String(c.name))
		var gi := c as GeometryInstance3D
		var mesh: Mesh = (c as MultiMeshInstance3D).multimesh.mesh if c is MultiMeshInstance3D else (c as MeshInstance3D).mesh
		if mesh == null or mesh.get_surface_count() != 1:
			multi_surface.append(String(c.name))
		if gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow_casters += 1
		instances += (c as MultiMeshInstance3D).multimesh.instance_count if c is MultiMeshInstance3D else 1
	var expected: PackedStringArray = ArenaBuilder.INDUSTRIAL_FAMILIES
	var same: bool = names.size() == expected.size()
	for n: String in expected:
		same = same and names.has(n)
	# Los contrafuertes pasaron de 36 mallas sueltas a 1 MultiMesh.
	var buttress := _arena().get_node_or_null("Geometry/Walls/Buttresses") as MultiMeshInstance3D
	var loose: int = _arena().get_node("Geometry/Walls").find_children("Buttress*", "MeshInstance3D", false, false).size()
	var ok: bool = same and multi_surface.is_empty() and shadow_casters <= 3 and instances >= 300 \
		and buttress != null and buttress.multimesh.instance_count == 68 and loose == 0
	_check("Visual: presupuesto de props industriales", ok,
		"familias %s, multi-superficie %s, con sombra %d, instancias %d, contrafuertes %s, sueltos %d" % [
			names, multi_surface, shadow_casters, instances, buttress.multimesh.instance_count if buttress else -1, loose])

## Regla innegociable: la arena solo tiene el sol; balizas y farolas son emisivas.
func _test_arena_no_new_lights() -> void:
	var arena := _arena()
	var lights: Array[Node] = arena.find_children("*", "Light3D", true, false)
	var omni_spot: int = 0
	for l: Node in lights:
		if l is OmniLight3D or l is SpotLight3D:
			omni_spot += 1
	var beacon := arena.get_node("Decor/Industrial/Beacons") as MultiMeshInstance3D
	var mat := beacon.material_override as StandardMaterial3D
	_check("Visual: sin luces dinámicas nuevas", lights.size() == 1 and lights[0] is DirectionalLight3D and omni_spot == 0
		and mat != null and mat.emission_enabled, "luces %d (omni/spot %d), balizas emisivas %s" % [lights.size(), omni_spot, mat != null and mat.emission_enabled])

## ACES + glow solo HDR + niebla exponencial (vale en Compatibility/web) y Settings ya
## no pisa la niebla de altura con 0.018: Bajo la apaga, Alto restaura la de la escena.
func _test_arena_environment() -> void:
	var arena := _arena()
	var env: Environment = (arena.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sun := arena.get_node("Sun") as DirectionalLight3D
	var elev: float = -sun.rotation_degrees.x
	var base: float = float(env.get_meta(&"fog_height_base", -1.0))
	var prev: int = Settings.quality
	Settings.set_quality(Settings.Quality.LOW)
	var low_fog: float = env.fog_height_density
	Settings.set_quality(Settings.Quality.HIGH)
	var high_fog: float = env.fog_height_density
	Settings.set_quality(prev)
	var far_mat := load("res://art/env/m_asphalt_far.tres") as ShaderMaterial
	var ok: bool = env.tonemap_mode == Environment.TONE_MAPPER_ACES and env.glow_bloom == 0.0 and env.glow_hdr_threshold >= 1.0 \
		and env.fog_mode == Environment.FOG_MODE_EXPONENTIAL and elev >= 25.0 and elev <= 35.0 \
		and base > 0.0 and low_fog == 0.0 and is_equal_approx(high_fog, base) \
		and far_mat != null and float(far_mat.get_shader_parameter(&"landing_marks")) == 0.0
	_check("Visual: entorno cinematográfico y niebla por perfil", ok,
		"ACES %s, bloom %.2f, umbral %.2f, niebla modo %d, sol %.0f°, altura base %.4f bajo %.4f alto %.4f" % [
			env.tonemap_mode == Environment.TONE_MAPPER_ACES, env.glow_bloom, env.glow_hdr_threshold, env.fog_mode, elev, base, low_fog, high_fog])

## StressBench: la escena carga y el resumen calcula bien FPS medio, 1 % bajo,
## percentiles y llamadas de dibujo (datos sintéticos: 99 frames de 10 ms + 1 de 50 ms).
func _test_stressbench_metrics() -> void:
	var scene := load("res://tools/bench/StressBench.tscn") as PackedScene
	var ms := PackedFloat32Array()
	var dc := PackedInt32Array()
	for i: int in 99:
		ms.append(10.0)
		dc.append(100)
	ms.append(50.0)
	dc.append(200)
	var bench_script: GDScript = load("res://tools/bench/StressBench.gd")
	var r: Dictionary = bench_script.summarize(ms, dc, dc, dc)
	var ok: bool = scene != null and r.frames == 100 and absf(r.ms_avg - 10.4) < 0.01 and absf(r.fps_avg - 96.15) < 0.1 \
		and absf(r.fps_1low - 20.0) < 0.01 and absf(r.ms_p99 - 10.0) < 0.01 and r.draw_max == 200 and absf(r.draw_avg - 101.0) < 0.01
	_check("Visual: StressBench mide FPS, 1 % bajo, percentiles y draw calls", ok, "%s" % [r])

## Regresión: todos los MultiMesh de la arena llevan sus transformaciones en la escena
## (antes la .tscn generada en headless no tenía buffer y la decoración era invisible).
func _test_arena_multimesh_data() -> void:
	var bad: PackedStringArray = []
	var total: int = 0
	var degenerate: int = 0
	for n: Node in _arena().find_children("*", "MultiMeshInstance3D", true, false):
		var f := n as MultiMeshFill
		if f == null or f.xforms.size() != f.multimesh.instance_count or f.xforms.is_empty():
			bad.append(String(n.name))
			continue
		total += f.xforms.size()
		for t: Transform3D in f.xforms:
			if absf(t.basis.determinant()) < 1e-6:
				degenerate += 1
	_check("Visual: MultiMesh de la arena con datos (no colapsados)", bad.is_empty() and degenerate == 0 and total >= 700,
		"sin datos %s · instancias %d · degeneradas %d" % [bad, total, degenerate])

# =====================================================================
# Salto visual · Fase B
# =====================================================================
func _mm(name: String) -> MultiMesh:
	return (_arena().find_child(name, true, false) as MultiMeshInstance3D).multimesh

## Cada perfil aplica sombras, SSAO, glow, niebla, partículas, destellos, tope de
## proyectiles y densidad de props; el modificador web quita MSAA/destellos y aclara.
func _test_quality_profiles() -> void:
	var prev_q: int = Settings.quality
	var prev_auto: bool = Settings.quality_auto
	var sun := _arena().get_node("Sun") as DirectionalLight3D
	var env: Environment = (_arena().get_node("WorldEnvironment") as WorldEnvironment).environment
	var barrels: MultiMesh = _mm("Barrels")
	var wall: MultiMesh = _mm("WallModules")
	var bad: PackedStringArray = []
	for q: int in 3:
		Settings.set_quality(q)
		var pr: Dictionary = Settings.PROFILES[q]
		var want_vis: int = -1 if float(pr.decor) >= 0.999 else int(barrels.instance_count * float(pr.decor))
		var ok: bool = sun.shadow_enabled == pr.shadows and env.ssao_enabled == pr.ssao and env.glow_enabled == pr.glow \
			and (env.fog_height_density > 0.0) == pr.height_fog and is_equal_approx(FX.particle_scale, pr.particles) \
			and FX.lights_enabled == pr.lights and Projectile.max_live_player == pr.proj[0] and Projectile.max_live_enemy == pr.proj[1] \
			and barrels.visible_instance_count == want_vis and wall.visible_instance_count == -1 \
			and (get_tree().root.msaa_3d != Viewport.MSAA_DISABLED) == pr.msaa
		if not ok:
			bad.append("%s(sombra %s ssao %s glow %s part %.2f luces %s proj %d/%d bidones %d)" % [pr.name, sun.shadow_enabled, env.ssao_enabled,
				env.glow_enabled, FX.particle_scale, FX.lights_enabled, Projectile.max_live_player, Projectile.max_live_enemy, barrels.visible_instance_count])
	# Modificador web/móvil sobre Alto.
	Settings.force_web_profile = true
	Settings.set_quality(Settings.Quality.HIGH)
	var web_ok: bool = get_tree().root.msaa_3d == Viewport.MSAA_DISABLED and not FX.lights_enabled \
		and Projectile.max_live_player == int(140 * 0.75) and barrels.visible_instance_count == int(barrels.instance_count * 0.8) \
		and String(Settings.profile().name).ends_with("Web")
	Settings.force_web_profile = false
	Settings.quality_auto = prev_auto
	Settings.quality = prev_q as Settings.Quality
	Settings.apply()
	_check("Fase B: perfiles Bajo/Medio/Alto + modificador Web aplican todo", bad.is_empty() and web_ok,
		"fallos %s · web %s" % [bad, web_ok])

## Detección: dedicada → Alto, integrada/web/móvil → Medio, software → Bajo; Auto y
## la calidad manual se guardan, y un archivo viejo con calidad guardada no pasa a Auto.
func _test_quality_detect_and_persist() -> void:
	var cases: Array = [
		[false, false, false, RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "NVIDIA GeForce RTX 3050 Laptop GPU", Settings.Quality.HIGH],
		[false, false, false, RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "Intel(R) Iris(R) Xe Graphics", Settings.Quality.MEDIUM],
		[false, false, false, RenderingDevice.DEVICE_TYPE_OTHER, "AMD Radeon RX 6600M", Settings.Quality.HIGH],
		[false, false, false, RenderingDevice.DEVICE_TYPE_OTHER, "AMD Radeon(TM) Graphics", Settings.Quality.MEDIUM],
		[true, true, false, RenderingDevice.DEVICE_TYPE_OTHER, "Adreno (TM) 740", Settings.Quality.MEDIUM],
		[false, false, true, RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "Mali-G78", Settings.Quality.MEDIUM],
		[false, false, false, RenderingDevice.DEVICE_TYPE_OTHER, "llvmpipe (LLVM 15.0.7, 256 bits)", Settings.Quality.LOW],
	]
	var wrong: Array = []
	for c: Array in cases:
		var r: Dictionary = Settings.classify(c[0], c[1], c[2], c[3], c[4])
		if r.quality != c[5]:
			wrong.append([c[4], r])
	var real_path: String = Settings.file_path
	var prev_q: int = Settings.quality
	var prev_auto: bool = Settings.quality_auto
	var prev_fps: bool = Settings.show_fps
	Settings.file_path = "user://settings_test_b.cfg"
	Settings.quality = Settings.Quality.LOW
	Settings.quality_auto = false
	Settings.show_fps = true
	Settings.save_settings()
	Settings.quality_auto = true
	Settings.show_fps = false
	var manual_ok: bool = Settings.load_settings() and not Settings.quality_auto and Settings.quality == Settings.Quality.LOW and Settings.show_fps
	# Archivo de una versión anterior: tiene calidad pero no la clave quality_auto.
	var cf := ConfigFile.new()
	cf.set_value("graphics", "quality", 2)
	cf.save(Settings.file_path)
	Settings.quality_auto = true
	var legacy_ok: bool = Settings.load_settings() and not Settings.quality_auto and Settings.quality == Settings.Quality.HIGH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.file_path))
	Settings.file_path = real_path
	Settings.quality = prev_q as Settings.Quality
	Settings.quality_auto = prev_auto
	Settings.show_fps = prev_fps
	Settings.apply()
	_check("Fase B: detección de perfil por GPU/plataforma y Auto persistente", wrong.is_empty() and manual_ok and legacy_ok,
		"errores %s · manual %s · archivo antiguo %s" % [wrong, manual_ok, legacy_ok])

## Tope estricto por bando (recicla el más viejo) y reutilización de nodos: 100 disparos
## con tope 20 dejan ≤ 20 vivos y, tras volver al pool, la segunda ráfaga casi no crea nodos.
func _test_projectile_pool_cap() -> void:
	await _reset_gv3()
	Projectile.clear_all()
	await _frames(2)
	var prev_cap: int = Projectile.max_live_player
	Projectile.max_live_player = 20
	var created0: int = Projectile.created_total
	var max_live: int = 0
	for i: int in 60:
		Projectile.fire(gv3, gv3.global_position + Vector3(0.0, 12.0, 0.0), Vector3.UP, 40.0, {"lifetime": 3.0})
		max_live = maxi(max_live, Projectile.live_count(false))
	var active_nodes: int = FX._root().get_children().filter(func(n: Node) -> bool: return n is Projectile and (n as Projectile)._active).size()
	var created1: int = Projectile.created_total
	await _frames(3)   # los reciclados salen del árbol y quedan listos para reutilizar
	var recycled0: int = Projectile.recycled_total
	for i: int in 40:
		Projectile.fire(gv3, gv3.global_position + Vector3(0.0, 12.0, 0.0), Vector3.UP, 40.0, {"lifetime": 3.0})
	var created2: int = Projectile.created_total
	# Enemigos: grupo enemy_projectiles limpio al liberar.
	var e: Node3D = main.get_node_or_null("Enemies/Enemy_Shooter") as Node3D
	if e == null:
		e = gv3
	for i: int in 5:
		Projectile.fire(e as CollisionObject3D, gv3.global_position + Vector3(0.0, 30.0, 0.0), Vector3.UP, 30.0,
			{"mask": CollisionLayers.ENEMY_PROJECTILE_MASK, "lifetime": 3.0})
	var grp: int = get_tree().get_nodes_in_group(&"enemy_projectiles").size()
	Projectile.clear_all()
	await _frames(2)
	var grp_after: int = get_tree().get_nodes_in_group(&"enemy_projectiles").size()
	Projectile.max_live_player = prev_cap
	var ok: bool = max_live <= 20 and active_nodes <= 20 and created1 - created0 <= 20 + 1 \
		and Projectile.recycled_total - recycled0 >= 15 and created2 - created1 <= 5 and grp == 5 and grp_after == 0
	_check("Fase B: proyectiles con tope por bando y pool (sin new/queue_free por disparo)", ok,
		"vivos máx %d · nodos activos %d · creados 1.ª ráfaga %d · reutilizados %d · creados 2.ª %d · grupo enemigo %d→%d" % [
			max_live, active_nodes, created1 - created0, Projectile.recycled_total - recycled0, created2 - created1, grp, grp_after])

## Temperatura → casco: 0→100 en pasos de 0,5 escribe ~50 veces (no 200), parado no
## escribe, y la sobrecarga (Fusión/Berserker) cambia el uniforme al instante.
func _test_hull_heat_cache() -> void:
	await _reset_gv3()
	var w := _weapons()
	w.heat = 0.0
	w.heat_changed.emit(0.0, false)
	await _frames(5)
	var mat: ShaderMaterial = gv3._hull_materials[0]
	var w0: int = gv3.hull_heat_writes
	for i: int in 201:
		w.heat_changed.emit(i * 0.5, false)
	var ramp_writes: int = gv3.hull_heat_writes - w0
	var heat_top: float = float(mat.get_shader_parameter(&"heat"))
	w.heat_changed.emit(0.0, false)
	w.heat = 0.0
	await _frames(5)
	var w1: int = gv3.hull_heat_writes
	await _frames(30)
	var idle_writes: int = gv3.hull_heat_writes - w1
	var ms := gv3.get_node("MeleeSystem") as MeleeSystem
	ms.berserk_time = 5.0
	await _frames(2)
	var over_on: float = float(mat.get_shader_parameter(&"overdrive"))
	ms.berserk_time = 0.0
	ms.berserk_cooldown = 0.0
	gv3.move_speed_multiplier = 1.0
	await _frames(2)
	var over_off: float = float(mat.get_shader_parameter(&"overdrive"))
	var resp: float = float(_find_role_mat("joint").get_shader_parameter(&"heat_response")) if _find_role_mat("joint") != null else -1.0
	w.heat = 0.0
	_check("Fase B: calor del arma → casco con caché (umbral 2 %) y sobrecarga", ramp_writes >= 40 and ramp_writes <= 55
		and is_equal_approx(heat_top, 1.0) and idle_writes == 0 and over_on == 1.0 and over_off == 0.0 and resp >= 0.99,
		"escrituras 0→100: %d · calor final %.2f · en reposo %d · sobrecarga %.0f→%.0f · respuesta rejillas %.2f" % [
			ramp_writes, heat_top, idle_writes, over_on, over_off, resp])

func _find_role_mat(role: String) -> ShaderMaterial:
	for m: ShaderMaterial in gv3._hull_materials:
		if String(m.get_meta("role", "")) == role:
			return m
	return null

## Chispas rasantes: aterrizaje duro las dispara y salen del pool de emisores (sin luces).
func _test_ground_sparks() -> void:
	await _reset_gv3(Vector3(-80.0, 30.0, 95.0))
	var c0: int = FX.ground_sparks_count
	var emitters0: int = FX._emitters.size()
	var lights0: int = get_tree().root.find_children("*", "OmniLight3D", true, false).size()
	gv3.velocity = Vector3(0.0, -45.0, 0.0)
	await _seconds(1.5)
	var fired: bool = FX.ground_sparks_count > c0
	FX.ground_sparks(gv3.global_position, Vector3.FORWARD, 1.0)
	var lights1: int = get_tree().root.find_children("*", "OmniLight3D", true, false).size()
	_check("Fase B: chispas rasantes al aterrizar fuerte, desde el pool y sin luces", fired and FX._emitters.size() <= FX.MAX_EMITTERS
		and lights1 <= lights0, "disparadas %s · emisores %d→%d (máx %d) · luces %d→%d" % [fired, emitters0, FX._emitters.size(), FX.MAX_EMITTERS, lights0, lights1])


# =====================================================================
# Controles táctiles estilo MOBA (Wild Rift)
# =====================================================================
var _moba_saved: TouchLayout

func _moba_on() -> TouchControls:
	var tc := _tc_on()
	_moba_saved = TouchLayout.new()
	_moba_saved.copy_from(Settings.touch_layout)
	Settings.touch_layout.apply_preset(TouchLayout.Preset.MOBA)
	Settings.touch_layout.ui_scale = 1.0
	tc._layout()
	return tc

func _moba_off() -> void:
	_tc_off()
	if _moba_saved != null:
		Settings.touch_layout.copy_from(_moba_saved)
	_tc()._layout()

## Toque rápido sobre un botón (mismo tick de pulsar/soltar + 2 frames).
func _tap_btn(idx: int, pos: Vector2) -> void:
	_touch(idx, pos, true)
	await _frames(2)
	_touch(idx, pos, false)

## Sin solapes, dentro del margen de gestos y lejos del joystick en 19,5:9, 20:9,
## 2400×1080 y tablet; escala global; preset por defecto y guardado; ajustes en Pausa.
func _test_moba_layout_screens() -> void:
	var tc := _moba_on()
	var tl: TouchLayout = Settings.touch_layout
	var problems: Array = []
	var screens: Array[Vector2] = [Vector2(2340, 1080), Vector2(2400, 1080), Vector2(1920, 1440), Vector2(1920, 1080)]
	for sc: float in [1.0, 1.25]:
		tl.ui_scale = sc
		for s: Vector2 in screens:
			if sc > 1.0 and s.y > 1080.0:
				continue   # escala 1,25 solo en teléfonos (en tablet sobra espacio)
			for pr: Array in tc.layout_problems(s):
				problems.append([sc, s, pr])
			var m: float = TouchLayout.safe_edge(s)
			var cz: Dictionary = tl.cancel_zone(s)
			for b: Dictionary in tc._buttons:
				var p: Vector2 = b.pos
				var r: float = b.r
				if b.id != &"pause" and (p.x - r < m or p.y - r < m or p.x + r > s.x - m or p.y + r > s.y - m):
					problems.append([sc, s, b.id, &"borde"])
				if b.id != &"pause" and p.distance_to(cz.pos) < r + float(cz.r):
					problems.append([sc, s, b.id, &"cancelar"])
	tl.ui_scale = 1.0
	var s0 := Vector2(2400, 1080)
	tc.layout_for(s0)
	var ids: Array = tc._buttons.map(func(b: Dictionary) -> StringName: return b.id)
	var wheel_ok: bool = TouchLayout.MOBA_WHEEL.all(func(id: StringName) -> bool: return ids.has(id)) \
		and ids.has(&"fire") and ids.has(&"melee") and ids.has(&"transform") and not ids.has(&"heavy") and not ids.has(&"jump")
	# Joystick nacido en la esquina: el aro queda dentro del margen seguro.
	var o: Vector2 = tc.safe_joystick_origin(Vector2(6, s0.y - 6), s0)
	var safe_ok: bool = o.x - tc.joystick_radius >= TouchLayout.safe_edge(s0) - 0.5 and o.y + tc.joystick_radius <= s0.y - TouchLayout.safe_edge(s0) + 0.5
	# Preset por defecto (instalación nueva) y respeto de un controles.cfg existente.
	var fresh_ok: bool = TouchLayout.new().preset == TouchLayout.Preset.MOBA
	var path := "user://test_moba_controles.cfg"
	var old := TouchLayout.new()
	old.apply_preset(TouchLayout.Preset.CLASSIC)
	old.ui_scale = 1.2
	old.save(path)
	var back := TouchLayout.new()
	var keep_ok: bool = back.load_from(path) and back.preset == TouchLayout.Preset.CLASSIC and is_equal_approx(back.ui_scale, 1.2)
	# Pausa → Táctil: escala y opacidad.
	var old_path: String = Settings.touch_file_path
	Settings.touch_file_path = "user://test_moba_pausa.cfg"
	var pm := main.get_node("PauseMenu") as PauseMenu
	pm.open()
	await _frames(2)
	var sv: float = 1.2 if is_equal_approx(pm.touch_scale_slider.value, 1.15) else 1.15
	var ov: float = 0.65 if is_equal_approx(pm.touch_opacity_slider.value, 0.6) else 0.6
	pm.touch_scale_slider.value = sv
	pm.touch_opacity_slider.value = ov
	var pause_ok: bool = is_equal_approx(tl.ui_scale, sv) and is_equal_approx(tl.opacity, ov)
	pm.close()
	await _frames(2)
	Settings.touch_file_path = old_path
	tc.layout_for(get_viewport().get_visible_rect().size)
	_moba_off()
	_check("MOBA: sin solapes ni bordes de gestos en 19,5:9, 20:9, 2400×1080 y tablet (y escala 1,25 en teléfonos); joystick seguro; MOBA por defecto; escala/opacidad en Pausa",
		problems.is_empty() and wheel_ok and safe_ok and fresh_ok and keep_ok and pause_ok,
		"problemas %s · abanico %s · joystick %s · defecto %s · respeta cfg %s · pausa %s (escala %.2f, opacidad %.2f)" % [problems, wheel_ok, safe_ok, fresh_ok, keep_ok, pause_ok, tl.ui_scale, tl.opacity])

## SkillWheelButton: cancelar (sin gasto), toque al blanco, mantener+arrastrar con
## indicador en el suelo, y BOOST (toque = dash, mantener = propulsión).
func _test_moba_wheel_gestures() -> void:
	await _reset_gv3()
	_clear_build(gv3.get_node("Build") as BuildManager)
	var tc := _moba_on()
	var w := _weapons()
	w.heat = 0.0
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 75.0))
	e.health = e.max_health
	await _frames(4)
	var size: Vector2 = get_viewport().get_visible_rect().size
	var cz: Dictionary = Settings.touch_layout.cancel_zone(size)
	# 1) Cancelar el CAÑÓN arrastrando a la "X": no dispara ni calienta.
	var cp: Vector2 = _btn_pos(tc, &"cannon")
	var sec0: float = w.secondary_ready_ratio()
	var heat0: float = w.heat
	_touch(0, cp, true)
	_drag(0, cp + Vector2(-60, -60), Vector2(-60, -60))
	_drag(0, cz.pos, cz.pos - cp)
	var over: bool = tc.wheel(&"cannon").over_cancel
	_touch(0, cz.pos, false)
	await _frames(6)
	var cancel_ok: bool = over and tc.last_wheel.get("result", -1) == SkillWheelButton.Result.CANCEL \
		and is_equal_approx(w.secondary_ready_ratio(), sec0) and is_equal_approx(w.heat, heat0) and int(tc.gesture_counts.get(&"wheel_cancel", 0)) == 1
	# 2) Toque: cañón al blanco fijado suave.
	await _tap_btn(0, cp)
	await _frames(30)   # E9: el tiro sale cuando el brazo termina de subir
	var tap_ok: bool = tc.last_wheel.get("result", -1) == SkillWheelButton.Result.TAP and tc.last_wheel.get("action") == &"fire_secondary" \
		and w.secondary_ready_ratio() < 1.0
	# 3) Mantener + arrastrar la SALVA hacia la derecha: indicador de área y apuntado manual.
	var sp: Vector2 = _btn_pos(tc, &"salvo")
	_touch(1, sp, true)
	_drag(1, sp + Vector2(120, 0), Vector2(120, 0))
	_drag(1, sp + Vector2(200, 0), Vector2(80, 0))
	await _frames(2)
	var ind: AimIndicator = tc.aim_indicator
	var ind_ok: bool = ind != null and ind.visible and int(ind.material().get_shader_parameter(&"shape")) == SkillWheelButton.Shape.CIRCLE
	_touch(1, sp + Vector2(200, 0), false)
	await _frames(1)
	var wd: Vector3 = tc.last_wheel.get("world_dir", Vector3.ZERO)
	var aim_ok: bool = tc.last_wheel.get("result", -1) == SkillWheelButton.Result.AIM and wd.x > 0.9 \
		and w.has_aim_override() and w.aim_override_dir().x > 0.9 and not ind.visible
	await _frames(4)
	var salvo_ok: bool = w.salvo_ready_ratio() < 1.0
	await _seconds(1.0)
	# 4) BOOST: un toque no hace nada; dos toques = dash; mantener en tierra = correr;
	#    en vuelo BOOST no cambia la altura: eso va en SUBIR y BAJAR.
	await _reset_gv3()
	var bp: Vector2 = _btn_pos(tc, &"boost")
	await _tap_btn(2, bp)
	var single_dash: bool = false
	for i: int in 8:
		await _frames(1)
		single_dash = single_dash or gv3.state_machine.current_name() == &"QuickBoost"
	await _seconds(0.5)
	await _tap_btn(2, bp)
	await _frames(3)
	await _tap_btn(2, bp)
	var boosted: bool = false
	for i: int in 8:
		await _frames(1)
		boosted = boosted or gv3.state_machine.current_name() == &"QuickBoost"
	boosted = boosted and not single_dash and int(tc.gesture_counts.get(&"boost_double", 0)) == 1
	await _seconds(0.8)
	await _reset_gv3()
	# Pista despejada: los zombis de las oleadas bloqueaban la carrera (prueba intermitente).
	var mask_before: int = await _clear_track()
	_touch(2, bp, true)
	Input.action_press(&"move_forward")
	await _seconds(0.9)
	var run_speed: float = Vector2(gv3.velocity.x, gv3.velocity.z).length()
	gv3.collision_mask = mask_before
	var sprinting: bool = gv3.touch_sprint and is_equal_approx(gv3.sprint_factor(), MechaController.TOUCH_SPRINT_MULT) \
		and int(tc.gesture_counts.get(&"hold_sprint", 0)) == 1 and not Input.is_action_pressed(&"jump_ascend") and run_speed > gv3.walk_speed * 1.05
	_touch(2, bp, false)
	Input.action_release(&"move_forward")
	await _frames(2)
	var sprint_off: bool = not gv3.touch_sprint
	# En vuelo (GV-3 caza): mantener BOOST no sube; SUBIR sí, girando la cámara al arrastrar.
	gv3.complete_transform(MechaController.Mode.JET)
	await _frames(2)
	tc._layout()
	var vlabel: String = ""
	for b: Dictionary in tc._buttons:
		if b.id == &"vertical":
			vlabel = b.label
	_touch(2, bp, true)
	await _seconds(0.5)
	var ascending: bool = not Input.is_action_pressed(&"jump_ascend") and vlabel == "SUBIR"
	_touch(2, bp, false)
	await _frames(2)
	var up: Vector2 = _btn_pos(tc, &"vertical")
	var dn: Vector2 = _btn_pos(tc, &"descend")
	var alt0: float = gv3.global_position.y
	var yaw0: float = gv3.camera_rig.yaw
	_touch(2, up, true)
	_drag(2, up + Vector2(-60, 0), Vector2(-60, 0))
	await _seconds(0.8)
	var alt1: float = gv3.global_position.y
	ascending = ascending and alt1 > alt0 + 2.0 and absf(gv3.camera_rig.yaw - yaw0) > 0.05
	_touch(2, up + Vector2(-60, 0), false)
	await _seconds(0.6)
	alt1 = gv3.global_position.y
	_touch(2, dn, true)
	await _seconds(0.6)
	ascending = ascending and dn.y > up.y and gv3.global_position.y < alt1 - 1.0
	# Volver a robot con el dedo en BAJAR: nada queda pulsado.
	gv3.complete_transform(MechaController.Mode.ROBOT)
	await _frames(2)
	_touch(2, dn, false)
	await _frames(2)
	ascending = ascending and not Input.is_action_pressed(&"descend") and tc._look_index < 0
	gv3.loadout.set_loadout(Loadout.Set.BLADE)   # E19: CORTE solo sale con la espada
	# Guardián: SUBIR, BAJAR y CORTE a la vista y sin solapes en todas las pantallas.
	gv3.complete_transform(MechaController.Mode.GUARDIAN)
	await _frames(2)
	for scr: Vector2 in [Vector2(2340, 1080), Vector2(2400, 1080), Vector2(1920, 1440), Vector2(1920, 1080)] as Array[Vector2]:
		ascending = ascending and tc.layout_problems(scr).is_empty()
	var fly_ids: Array = tc._buttons.filter(func(b: Dictionary) -> bool: return tc._button_visible(b)).map(func(b: Dictionary) -> StringName: return b.id)
	ascending = ascending and fly_ids.has(&"melee") and fly_ids.has(&"descend") and fly_ids.has(&"vertical")
	tc._layout()
	var asc_off: bool = not Input.is_action_pressed(&"jump_ascend") and sprint_off and sprinting
	gv3.complete_transform(MechaController.Mode.ROBOT)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.global_position += Vector3(0.0, -500.0, 0.0)
	_moba_off()
	_check("MOBA SkillWheel: cancelar en la X sin gasto, toque al blanco, mantener+arrastrar con indicador de área, BOOST: 2 toques = dash, mantener = correr; en vuelo SUBIR y BAJAR propios",
		cancel_ok and tap_ok and ind_ok and aim_ok and salvo_ok and boosted and ascending and asc_off,
		"cancelar %s · toque %s · indicador %s · apuntado %s (dir %s) · salva %s · dash ×2 %s · correr %s · subir %s/%s" % [cancel_ok, tap_ok, ind_ok, aim_ok, wd, salvo_ok, boosted, sprinting, ascending, asc_off])

## ATAQUE a < 6 m: toque corto = espada; mantener = ráfaga, igual que lejos.
## ESPADA: toque = combo, mantener = golpe pesado cargado (también sin gestos).
func _test_moba_auto_melee_priority() -> void:
	await _reset_gv3()
	var tc := _moba_on()
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 91.0))
	e.health = e.max_health
	gv3.loadout.set_loadout(Loadout.Set.BLADE)   # E19: con la espada en la mano
	await _frames(4)
	var fp: Vector2 = _btn_pos(tc, &"fire")
	var near_ready: bool = tc.auto_melee_ready()
	await _tap_btn(0, fp)
	await _frames(3)
	var st: StringName = gv3.state_machine.current_name()
	var tap_ok: bool = near_ready and st == &"MeleeAttack" and int(tc.gesture_counts.get(&"auto_melee", 0)) == 1
	await _seconds(1.2)
	# Con las armas, mantener el ATAQUE cerca: ráfaga (ni espada ni golpe pesado).
	await _reset_gv3()
	e.global_position = Vector3(-80.0, 0.0, 91.0)
	_touch(0, fp, true)
	await _seconds(0.45)
	var hold_ok: bool = Input.is_action_pressed(&"fire_primary") and not Input.is_action_pressed(&"heavy") \
		and gv3.state_machine.current_name() != &"MeleeAttack" and int(tc.gesture_counts.get(&"auto_melee", 0)) == 1
	_touch(0, fp, false)
	await _frames(2)
	var released: bool = not Input.is_action_pressed(&"fire_primary")
	await _seconds(0.5)
	# Mantener CORTE: golpe pesado, aunque los gestos estén apagados (es su única vía).
	await _reset_gv3()
	gv3.loadout.set_loadout(Loadout.Set.BLADE)
	await _frames(2)
	e.global_position = Vector3(-80.0, 0.0, 91.0)
	var gestures0: bool = Settings.touch_layout.gestures
	Settings.touch_layout.gestures = false
	var sp: Vector2 = _btn_pos(tc, &"melee")
	_touch(0, sp, true)
	await _seconds(0.5)
	hold_ok = hold_ok and Input.is_action_pressed(&"heavy") and gv3.state_machine.current_name() == &"MeleeAttack"
	_touch(0, sp, false)
	await _frames(2)
	Settings.touch_layout.gestures = gestures0
	released = released and not Input.is_action_pressed(&"heavy") and not Input.is_action_pressed(&"melee")
	await _seconds(1.5)
	# Lejos: el toque dispara (sin espada automática).
	gv3.loadout.set_loadout(Loadout.Set.GUNS)
	e.global_position = Vector3(-80.0, 0.0, 70.0)
	await _frames(2)
	var far_ok: bool = not tc.auto_melee_ready()
	await _tap_btn(0, fp)
	await _frames(2)
	far_ok = far_ok and int(tc.gesture_counts.get(&"auto_melee", 0)) == 1
	# Lejos y manteniendo: ráfaga.
	_touch(0, fp, true)
	await _seconds(0.4)
	far_ok = far_ok and Input.is_action_pressed(&"fire_primary") and not Input.is_action_pressed(&"heavy")
	_touch(0, fp, false)
	await _frames(2)
	# CORTE visible en robot con la espada y oculto en vehículo.
	gv3.loadout.set_loadout(Loadout.Set.BLADE)
	await _frames(2)
	tc._layout()
	var mb: Dictionary = {}
	for b: Dictionary in tc._buttons:
		if b.id == &"melee":
			mb = b
	var blade_robot: bool = not mb.is_empty() and tc._button_visible(mb)
	gv3.complete_transform(MechaController.Mode.JET)
	var blade_jet: bool = tc._button_visible(mb)
	gv3.complete_transform(MechaController.Mode.ROBOT)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.global_position += Vector3(0.0, -500.0, 0.0)
	_moba_off()
	_check("MOBA ataque dual: cerca toque = espada; mantener siempre dispara; mantener CORTE = golpe pesado; CORTE contextual",
		tap_ok and hold_ok and released and far_ok and blade_robot and not blade_jet,
		"toque cerca → %s · mantener %s/%s · lejos %s · espada robot %s / vehículo %s" % [st, hold_ok, released, far_ok, blade_robot, blade_jet])

## Abanico contextual por forma: Robot → Vehículo (M-9 jeep) → Heli → Robot;
## GV-3 en vuelo; prioridad de la DEFINITIVA frente al Full Burst.
func _test_moba_context_forms() -> void:
	await _reset_gv3()
	var tc := _moba_on()
	gv3.apply_chassis(_chassis("m9_valkyr"))
	await _reset_gv3()
	var c_robot: Dictionary = tc.moba_context()
	gv3.complete_transform(MechaController.Mode.JET)
	var c_jeep: Dictionary = tc.moba_context()
	tc._layout()
	var jeep_label: String = ""
	for b: Dictionary in tc._buttons:
		if b.id == &"boost":
			jeep_label = b.label
	gv3.complete_transform(MechaController.Mode.GUARDIAN)
	var c_heli: Dictionary = tc.moba_context()
	gv3.complete_transform(MechaController.Mode.ROBOT)
	var c_back: Dictionary = tc.moba_context()
	var m9_ok: bool = c_robot.form == &"robot" and c_robot.boost == "BOOST" and c_robot.ult_action == &"special" \
		and c_jeep.form == &"vehicle" and c_jeep.boost == "TURBO" and jeep_label == "TURBO" and c_jeep.ult != c_robot.ult \
		and c_heli.form == &"heli" and c_heli.ult_action == &"burst" and c_heli.salvo == "S. AÉREA" and c_back.form == &"robot"
	# GV-3: caza en vuelo.
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	gv3.complete_transform(MechaController.Mode.JET)
	var c_fly: Dictionary = tc.moba_context()
	gv3.complete_transform(MechaController.Mode.ROBOT)
	var fly_ok: bool = c_fly.form == &"flight" and c_fly.boost == "IMPULSO"
	# DEFINITIVA: con especial listo y Full Burst al 100 % → toque = especial, mantener = Full Burst.
	gv3.burst = gv3.burst_max
	var tap_special: bool = tc._ult_action(false) == &"special" and tc.special_available()
	var hold_burst: bool = tc._ult_action(true) == &"burst"
	# Mantener la DEFINITIVA de verdad → estado FullBurst.
	var up: Vector2 = _btn_pos(tc, &"special")
	_touch(0, up, true)
	await _seconds(0.55)
	_touch(0, up, false)
	var went_burst: bool = false
	for i: int in 10:
		await _frames(1)
		went_burst = went_burst or gv3.state_machine.current_name() == &"FullBurst"
	await _seconds(3.0)
	await _reset_gv3()
	gv3.burst = 0.0
	_moba_off()
	_check("MOBA contextual: Robot/Vehículo/Heli (M-9) y vuelo (GV-3) cambian el abanico; DEFINITIVA: toque = especial, mantener = Full Burst",
		m9_ok and fly_ok and tap_special and hold_burst and went_burst,
		"M-9 %s (%s / %s / %s) · vuelo %s · toque especial %s · mantener burst %s · FullBurst %s" % [m9_ok, c_robot, c_jeep, c_heli, fly_ok, tap_special, hold_burst, went_burst])

## Selector de forma: toque cicla; mantener abre el radial y elegir salta directo
## (encadenando pasos); Kage muestra la fusión como 3.ª opción.
func _test_moba_form_selector() -> void:
	await _reset_gv3()
	var tc := _moba_on()
	gv3.apply_chassis(_chassis("m9_valkyr"))
	await _reset_gv3()
	var opts: Array[int] = tc.form_options()
	var tp: Vector2 = _btn_pos(tc, &"transform")
	# Toque: Robot → Vehículo.
	await _tap_btn(0, tp)
	for i: int in 150:
		await _frames(1)
		if gv3.mode == MechaController.Mode.JET and gv3.state_machine.current_name() != &"Transform":
			break
	var tap_ok: bool = gv3.mode == MechaController.Mode.JET
	await _seconds(0.3)
	gv3.energy = gv3.max_energy
	# Mantener: radial → 3.ª forma (helicóptero).
	tc._layout()
	tp = _btn_pos(tc, &"transform")
	_touch(0, tp, true)
	await _seconds(0.4)
	var radial_open: bool = tc._form_radial
	var target: Vector2 = Vector2.ZERO
	for o: Dictionary in tc.form_radial_positions():
		if o.form == TouchControls.Form.THIRD:
			target = o.pos
	_drag(0, target, target - tp)
	_touch(0, target, false)
	for i: int in 200:
		await _frames(1)
		if gv3.mode == MechaController.Mode.GUARDIAN and gv3.state_machine.current_name() != &"Transform":
			break
	var radial_ok: bool = radial_open and gv3.mode == MechaController.Mode.GUARDIAN
	await _seconds(0.3)
	gv3.energy = gv3.max_energy
	# Radial desde Heli → Vehículo: encadena Heli → Robot → Jeep sin más toques.
	tc._layout()
	tp = _btn_pos(tc, &"transform")
	_touch(0, tp, true)
	await _seconds(0.4)
	for o: Dictionary in tc.form_radial_positions():
		if o.form == TouchControls.Form.VEHICLE:
			target = o.pos
	_drag(0, target, target - tp)
	_touch(0, target, false)
	for i: int in 300:
		await _frames(1)
		gv3.energy = gv3.max_energy
		if gv3.mode == MechaController.Mode.JET and gv3.state_machine.current_name() != &"Transform":
			break
	var chain_ok: bool = gv3.mode == MechaController.Mode.JET and tc.pending_form() == -1
	# Kage-Pyro: la fusión aparece como opción (no es una forma del ciclo).
	gv3.apply_chassis(_chassis("kage_pyro"))
	await _reset_gv3()
	var kopts: Array[int] = tc.form_options()
	var kage_ok: bool = kopts.has(TouchControls.Form.FUSION) and tc.next_cycle_form() != TouchControls.Form.FUSION
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	_moba_off()
	_check("MOBA selector de forma: toque cicla (Robot→Jeep), mantener abre radial (→Heli), salto directo encadenado (Heli→Jeep), fusión del Kage",
		opts.size() == 3 and tap_ok and radial_ok and chain_ok and kage_ok,
		"opciones %s · toque %s · radial %s · encadenado %s · Kage %s" % [opts, tap_ok, radial_ok, chain_ok, kopts])

## Purga tocando la Temperatura (solo en ámbar/rojo), fijar tocando al enemigo,
## cambio de blanco y el indicador sin luces ni sombras.
func _test_moba_purge_lock_indicator() -> void:
	await _reset_gv3()
	_clear_build(gv3.get_node("Build") as BuildManager)
	var tc := _moba_on()
	var hud := main.get_node("HUD") as HUD
	hud.set_touch_layout(true)
	await _frames(2)
	var w := _weapons()
	var hr: Rect2 = hud.heat_touch_rect()
	# Temperatura baja: tocar no purga.
	w.heat = 30.0
	_touch(0, hr.get_center(), true)
	_touch(0, hr.get_center(), false)
	await _frames(2)
	var cold_ok: bool = int(tc.gesture_counts.get(&"hud_purge", 0)) == 0 and w.heat > 25.0 and w.heat <= 30.0
	# Zona ámbar: tocar purga.
	w.heat = 90.0
	_touch(0, hr.get_center(), true)
	_touch(0, hr.get_center(), false)
	await _frames(2)
	var purge_ok: bool = int(tc.gesture_counts.get(&"hud_purge", 0)) == 1 and w.heat < 60.0
	# Tocar un enemigo en pantalla lo fija.
	var e1 := _activate("Enemy_Static", Vector3(-78.0, 0.0, 78.0))
	var e2 := _activate("Enemy_Shooter", Vector3(-71.0, 0.0, 76.0))
	e2.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(6)
	var cam: Camera3D = gv3.camera_rig.camera
	var p1: Vector2 = cam.unproject_position(e1.get_aim_point() if e1.has_method(&"get_aim_point") else e1.global_position)
	_touch(3, p1, true)
	await _frames(2)
	_touch(3, p1, false)
	await _frames(3)
	var tap_lock: bool = gv3.camera_rig.lock_target == e1 and int(tc.gesture_counts.get(&"tap_lock", 0)) == 1
	# Botón BLANCO: pasa al otro enemigo.
	var lp: Vector2 = _btn_pos(tc, &"lock")
	await _tap_btn(4, lp)
	await _frames(3)
	var cycled: bool = gv3.camera_rig.lock_target == e2
	if is_instance_valid(gv3.camera_rig.lock_target):
		await _tap(IN.LOCK_ON)
	# Indicador: sin luces nuevas, sin sombras y sin sombreado.
	var lights0: int = _count_lights(main)
	var ind: AimIndicator = tc.aim_indicator
	var cp: Vector2 = _btn_pos(tc, &"cannon")
	_touch(5, cp, true)
	_drag(5, cp + Vector2(0, -200), Vector2(0, -200))
	await _frames(2)
	var shown: bool = ind != null and ind.visible
	_touch(5, cp + Vector2(0, -200), false)
	await _frames(2)
	var ind_ok: bool = shown and not ind.visible and _count_lights(main) == lights0 \
		and ind.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and AimIndicator.SHADER_CODE.contains("unshaded")
	for e: DummyEnemy in [e1, e2]:
		e.process_mode = Node.PROCESS_MODE_DISABLED
		e.global_position += Vector3(0.0, -500.0, 0.0)
	w.heat = 0.0
	hud.set_touch_layout(false)
	_moba_off()
	_check("MOBA: purga tocando la Temperatura (solo ámbar/rojo), fijar tocando al enemigo, cambio de blanco e indicador sin luces/sombras",
		cold_ok and purge_ok and tap_lock and cycled and ind_ok,
		"frío %s · purga %s · tocar fija %s (toque en %s) · cambiar blanco %s · indicador %s" % [cold_ok, purge_ok, tap_lock, p1, cycled, ind_ok])

func _count_lights(n: Node) -> int:
	var c: int = 1 if n is Light3D else 0
	for ch: Node in n.get_children():
		c += _count_lights(ch)
	return c

func _key_event(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

## Mantiene una tecla real y devuelve los golpes que empezaron hasta 0,3 s después de soltarla.
func _key_attacks(code: Key, hold: float) -> Array[String]:
	var got: Array[String] = []
	var rec := func(label: String) -> void: got.append(label)
	_melee().attack_started.connect(rec)
	if code == KEY_F:
		_arm_for(IN.MELEE)
	_key_event(code, true)
	await _seconds(hold)
	_key_event(code, false)
	await _seconds(0.3)
	_melee().attack_started.disconnect(rec)
	return got

## PC: F toque = ligero; F mantenida = pesado (sin ligero antes) o cargado; G no ataca.
func _test_slash_key() -> void:
	await _reset_gv3()
	var tap: Array[String] = await _key_attacks(KEY_F, 0.06)
	# F y luego F mantenida, dentro de la ventana del combo = lanzador.
	var launcher: Array[String] = await _key_attacks(KEY_F, 0.4)
	await _seconds(2.0)
	await _reset_gv3()
	var heavy: Array[String] = await _key_attacks(KEY_F, 0.4)
	await _seconds(2.0)
	await _reset_gv3()
	var charged: Array[String] = await _key_attacks(KEY_F, 0.9)
	await _seconds(2.0)
	await _reset_gv3()
	var g: Array[String] = await _key_attacks(KEY_G, 0.5)
	await _tap(IN.JUMP_ASCEND)
	await _seconds(0.25)
	var air: Array[String] = await _key_attacks(KEY_F, 0.3)
	await _seconds(2.0)
	await _reset_gv3()
	var clean: bool = not Input.is_action_pressed(IN.HEAVY) and not Input.is_action_pressed(IN.MELEE)
	_check("PC: F toque = ligero, F mantenida = pesado (o carga), G ya no ataca",
		tap == ["combo"] and launcher == ["launcher"] and heavy == ["heavy"] and charged == ["charged"]
			and g.is_empty() and air == ["plunge"] and clean,
		"toque %s · F, F mantenida %s · mantener %s · más tiempo %s · G %s · aire %s" % [tap, launcher, heavy, charged, g, air])

## PC / mando: Shift (o B) mantenido = correr rápido; dos toques = dash (Quick Boost).
func _test_sprint_dash_keys() -> void:
	await _reset_gv3()
	var shift_ok: bool = false
	for ev: InputEvent in InputMap.action_get_events(&"sprint"):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_SHIFT:
			shift_ok = true
	# C = dash directo; ninguna acción usa Ctrl en web (Ctrl + W cierra la pestaña) y ninguna tecla se repite.
	var dash_keys: Array = []
	var used: Dictionary = {}
	var clash: Array = []
	for act: StringName in InputMap.get_actions():
		if String(act).begins_with("ui_"):
			continue
		for ev: InputEvent in InputMap.action_get_events(act):
			if not ev is InputEventKey:
				continue
			var kc: Key = (ev as InputEventKey).physical_keycode
			if act == &"quick_boost":
				dash_keys.append(kc)
			if used.has(kc) or (kc == KEY_CTRL and OS.has_feature("web")):
				clash.append([act, used.get(kc, ""), OS.get_keycode_string(kc)])
			used[kc] = act
	shift_ok = shift_ok and dash_keys == [KEY_C] and used.get(KEY_Z) == &"descend" and clash.is_empty()
	var pad_ok: bool = InputSetup.JOY_MAP.get(&"sprint", []) == ["b", JOY_BUTTON_B] and not InputSetup.JOY_MAP.has(&"quick_boost")
	# Un toque: no hay dash.
	Input.action_press(&"sprint")
	await _frames(2)
	Input.action_release(&"sprint")
	var single: bool = false
	for i: int in 12:
		await _frames(1)
		single = single or gv3.state_machine.current_name() == &"QuickBoost"
	await _seconds(0.4)
	# C: una pulsación = dash.
	var direct: bool = false
	await _tap(&"quick_boost")
	for i: int in 10:
		await _frames(1)
		direct = direct or gv3.state_machine.current_name() == &"QuickBoost"
	await _seconds(0.8)
	# Dos toques seguidos: dash.
	Input.action_press(&"sprint")
	await _frames(2)
	Input.action_release(&"sprint")
	await _frames(3)
	Input.action_press(&"sprint")
	await _frames(1)
	Input.action_release(&"sprint")
	var dashed: bool = false
	for i: int in 10:
		await _frames(1)
		dashed = dashed or gv3.state_machine.current_name() == &"QuickBoost"
	await _seconds(0.8)
	# Mantener: corre más rápido que caminando.
	await _reset_gv3()
	Input.action_press(&"move_forward")
	await _seconds(0.8)
	var walk: float = Vector2(gv3.velocity.x, gv3.velocity.z).length()
	Input.action_press(&"sprint")
	await _seconds(0.8)
	var run: float = Vector2(gv3.velocity.x, gv3.velocity.z).length()
	var factor_ok: bool = is_equal_approx(gv3.sprint_factor(), MechaController.TOUCH_SPRINT_MULT)
	Input.action_release(&"sprint")
	Input.action_release(&"move_forward")
	await _frames(2)
	var off_ok: bool = is_equal_approx(gv3.sprint_factor(), 1.0)
	await _reset_gv3()
	_check("PC/mando: Shift (B) mantener = correr, dos toques o C = dash, un toque no hace dash; teclas sin choques",
		direct and shift_ok and pad_ok and not single and dashed and run > walk * 1.15 and factor_ok and off_ok,
		"C directo %s · choques %s · Shift→sprint %s · B→sprint %s · un toque dash %s · doble %s · velocidad %.1f → %.1f · factor %s/%s" % [direct, clash, shift_ok, pad_ok, single, dashed, walk, run, factor_ok, off_ok])

## MOBA: botón vertical = SALTO en tierra (y SUBIR en vuelo).
func _test_moba_jump_button() -> void:
	await _reset_gv3()
	var tc := _moba_on()
	var vp: Vector2 = _btn_pos(tc, &"vertical")
	var y0: float = gv3.global_position.y
	_touch(0, vp, true)
	var jumped: bool = false
	for i: int in 30:
		await _frames(1)
		jumped = jumped or gv3.global_position.y > y0 + 0.5
	_touch(0, vp, false)
	await _seconds(1.5)
	var released: bool = not Input.is_action_pressed(&"jump_ascend")
	await _reset_gv3()
	_moba_off()
	_check("MOBA: botón SALTO en tierra salta y se suelta limpio",
		jumped and released, "salto %s · suelto %s" % [jumped, released])

# =====================================================================
# Etapa 4.9a · Vuelo con inercia, postura y respuesta de cámara
# =====================================================================
## Pasa a caza (GV-3, armado limpio) y lo deja flotando a `alt` metros.
func _to_jet(alt: float = 18.0) -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	_clear_build(gv3.get_node("Build") as BuildManager)
	await _frames(2)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.15)
	gv3.global_position.y = alt
	gv3.velocity = Vector3.ZERO
	gv3.thrust_spool = 0.0
	gv3.energy = gv3.max_energy
	gv3.reset_physics_interpolation()
	await _frames(3)

func _back_to_robot() -> void:
	_release_all()
	if gv3.mode != MechaController.Mode.ROBOT:
		await _tap(IN.TRANSFORM)
		await _seconds(gv3.transform_duration + 0.2)
	await _seconds(1.5)

## Empuje con régimen: arranca suave, llega a la punta y al soltar planea (frena
## más lento de lo que acelera). La vertical también sube en curva y conserva inercia.
func _test_flight_inertia() -> void:
	await _to_jet()
	var top: float = gv3.flight_speed
	Input.action_press(IN.MOVE_FORWARD)
	await _frames(6)
	var early: float = gv3.horizontal_speed()
	var t_up: float = 6.0 / 60.0
	while gv3.horizontal_speed() < top * 0.5 and t_up < 5.0:
		await _frames(1)
		t_up += 1.0 / 60.0
	await _seconds(3.0)
	var peak: float = gv3.horizontal_speed()
	Input.action_release(IN.MOVE_FORWARD)
	var t_down: float = 0.0
	while gv3.horizontal_speed() > peak * 0.5 and t_down < 8.0:
		await _frames(1)
		t_down += 1.0 / 60.0
	# Vertical: subir en curva y seguir subiendo un instante al soltar.
	gv3.velocity = Vector3.ZERO
	gv3.thrust_spool = 0.0
	Input.action_press(IN.JUMP_ASCEND)
	await _frames(6)
	var vy_early: float = gv3.velocity.y
	await _seconds(1.2)
	var vy_full: float = gv3.velocity.y
	Input.action_release(IN.JUMP_ASCEND)
	await _frames(8)
	var vy_carry: float = gv3.velocity.y
	await _seconds(1.5)
	var vy_settled: float = absf(gv3.velocity.y)
	await _back_to_robot()
	var ok: bool = early < top * 0.12 and absf(peak - top) < top * 0.06 and t_down > t_up * 1.3 \
		and vy_early < gv3.flight_vertical_speed * 0.4 and vy_full > gv3.flight_vertical_speed * 0.9 \
		and vy_carry > vy_full * 0.4 and vy_settled < 1.0
	_check("Vuelo con inercia: el empuje arranca con régimen (no instantáneo), alcanza la punta, al soltar planea (frena más lento de lo que acelera); la vertical sube en curva y conserva inercia al soltar",
		ok, "0,1 s %.1f m/s · 50 %% en %.2f s · punta %.1f/%.0f · cae al 50 %% en %.2f s · vy 0,1 s %.1f → %.1f · al soltar %.1f · estable %.2f" % [
			early, t_up, peak, top, t_down, vy_early, vy_full, vy_carry, vy_settled])

## Quick Boost en vuelo y en el aire conserva el momento previo (encadenar sin cortes);
## en suelo la distancia sigue exacta (la cubre _test_quick_boost).
func _test_boost_momentum() -> void:
	await _to_jet()
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(2.5)
	Input.action_release(IN.MOVE_FORWARD)
	var fwd0: float = -gv3.velocity.z
	Input.action_press(IN.MOVE_RIGHT)
	await _tap(IN.QUICK_BOOST)
	var boosted: bool = gv3.state_machine.current_name() == &"QuickBoost"
	await _seconds(gv3.boost_duration)
	Input.action_release(IN.MOVE_RIGHT)
	var fwd_jet: float = -gv3.velocity.z
	var side_jet: float = gv3.velocity.x
	await _back_to_robot()
	# Robot en el aire: avanza, boost lateral y conserva parte del avance.
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	await _tap(IN.JUMP_ASCEND)
	Input.action_press(IN.JUMP_ASCEND)
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(0.8)
	var fwd_r0: float = -gv3.velocity.z
	Input.action_release(IN.MOVE_FORWARD)
	Input.action_press(IN.MOVE_RIGHT)
	await _tap(IN.QUICK_BOOST)
	await _seconds(gv3.boost_duration - 2.0 / 60.0)
	var fwd_r: float = -gv3.velocity.z
	var side_r: float = gv3.velocity.x
	_release_all()
	await _seconds(2.0)
	var ok: bool = boosted and fwd0 > gv3.flight_speed * 0.7 and fwd_jet > fwd0 * 0.3 and side_jet > 0.0 \
		and fwd_r0 > 5.0 and fwd_r > 0.5 and side_r > 0.0
	_check("Quick Boost con momento: en vuelo y en el aire el boost lateral suma al avance previo (no lo borra) y decae suave",
		ok, "caza: avance %.1f → %.1f m/s, lateral %.1f · robot aéreo: avance %.1f → %.1f m/s, lateral %.1f" % [fwd0, fwd_jet, side_jet, fwd_r0, fwd_r, side_r])

## Masa y carga: un chasis más pesado acelera y arranca más lento; la sobrecarga
## resta empuje de vuelo (fórmula de LoadModel).
func _test_flight_mass_load() -> void:
	var speeds: Array[float] = []
	var m0: float = gv3.mass
	for m: float in [1.0, 1.8]:
		await _to_jet()
		gv3.mass = m
		Input.action_press(IN.MOVE_FORWARD)
		await _seconds(1.0)
		speeds.append(gv3.horizontal_speed())
		Input.action_release(IN.MOVE_FORWARD)
		gv3.mass = m0
		await _back_to_robot()
	var c := ChassisData.new()
	c.base_mass = 40.0
	c.mass_limit = 78.0
	c.en_capacity = 70.0
	var heavy := PartData.new()
	heavy.mass = 57.5
	var mods: Dictionary = LoadModel.modifiers(LoadModel.compute(c, [heavy]))
	var load_ok: bool = is_equal_approx(float(mods.get(&"flight_acceleration", 0.0)), -LoadModel.ACCEL_PEN * 0.5) \
		and is_equal_approx(float(mods.get(&"hover_thrust", 0.0)), -LoadModel.ACCEL_PEN * 0.5) \
		and LoadModel.modifiers(LoadModel.compute(c, [])).is_empty()
	_check("Vuelo pesa según masa y carga: masa 1,8 acelera menos que 1,0 en el mismo tiempo; la sobrecarga resta empuje de vuelo/hover",
		speeds[1] < speeds[0] * 0.9 and load_ok,
		"1 s de empuje: masa 1,0 → %.1f m/s · masa 1,8 → %.1f m/s · carga %s" % [speeds[0], speeds[1], load_ok])

## Postura: el robot se alabea en el boost lateral aéreo y cabecea al avanzar; el
## caza levanta el morro al subir; al aterrizar todo vuelve a 0 (sin quedar rígido).
func _test_air_pose() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	await _tap(IN.JUMP_ASCEND)
	Input.action_press(IN.JUMP_ASCEND)
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(0.7)
	var pitch_fwd: float = gv3.air_pose_deg().x
	Input.action_release(IN.MOVE_FORWARD)
	Input.action_press(IN.MOVE_RIGHT)
	await _tap(IN.QUICK_BOOST)
	var roll: float = 0.0
	for i: int in 16:
		await _frames(1)
		roll = maxf(roll, absf(gv3.air_pose_deg().y))
	_release_all()
	await _seconds(2.5)
	var grounded: bool = gv3.is_on_floor()
	var rest: float = gv3.air_pose_deg().length()
	var pos_ok: bool = gv3.robot_form.position.distance_to(gv3._robot_form_base) < 0.01
	# Caza: morro arriba al ascender.
	await _to_jet()
	Input.action_press(IN.JUMP_ASCEND)
	await _seconds(0.6)
	var frame := gv3.get_pivot(&"Airframe")
	var nose_up: float = rad_to_deg(frame.rotation.x) if frame != null else 0.0
	Input.action_release(IN.JUMP_ASCEND)
	await _back_to_robot()
	_check("Postura dinámica: cabeceo al avanzar en el aire, alabeo en boost lateral, morro arriba al subir en caza y vuelta a 0 al aterrizar",
		pitch_fwd < -4.0 and roll > 6.0 and grounded and rest < 0.5 and pos_ok and nose_up > 4.0,
		"cabeceo %.1f° · alabeo máx %.1f° · en suelo %s → %.2f° (pos %s) · morro caza %.1f°" % [pitch_fwd, roll, grounded, rest, pos_ok, nose_up])

## Cámara en vuelo: retraso mayor pero con tope suave (sin tirones entre cuadros),
## FOV acotado y vibración de propulsores solo en el aire.
func _test_flight_camera() -> void:
	await _to_jet()
	var rig := gv3.camera_rig
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(1.5)
	rig.reset_flight_metrics()
	var fov_max: float = 0.0
	for i: int in 3:
		gv3.energy = gv3.max_energy
		await _tap(IN.QUICK_BOOST)
		for f: int in 24:
			await get_tree().process_frame
			fov_max = maxf(fov_max, rig.camera.fov)
	var lag_max: float = rig.max_lag_seen
	var step: float = rig.max_lag_step
	Input.action_release(IN.MOVE_FORWARD)
	await _back_to_robot()
	var calm_rot: float = rig.camera.rotation.length()
	_check("Cámara de vuelo: más retraso con velocidad pero con tope suave (sin tirón entre cuadros), FOV acotado y sin vibración de propulsores en suelo",
		lag_max <= rig.flight_max_lag + 0.01 and lag_max > rig.max_follow_lag * 0.5 and step < 1.2 and fov_max <= rig.max_total_fov + 0.01 and calm_rot < 0.01,
		"retraso máx %.2f m (tope %.1f) · salto máx entre cuadros %.2f m · FOV máx %.1f° · rotación en suelo %.4f" % [lag_max, rig.flight_max_lag, step, fov_max, calm_rot])

## FX: estelas del robot en boost aéreo (pool de cintas), polvo del vuelo rasante con
## ritmo limitado, todo se apaga al aterrizar y no se crean luces nuevas.
func _test_flight_fx() -> void:
	var lights0: int = get_tree().root.find_children("*", "Light3D", true, false).size()
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	await _tap(IN.JUMP_ASCEND)
	Input.action_press(IN.JUMP_ASCEND)
	await _seconds(0.5)
	Input.action_press(IN.MOVE_RIGHT)
	await _tap(IN.QUICK_BOOST)
	var owned: int = 0
	for i: int in 12:
		await _frames(1)
		owned = maxi(owned, FXRibbons.instance().owned_count(gv3))
	_release_all()
	await _seconds(2.5)
	var after_land: int = FXRibbons.instance().owned_count(gv3)
	# Vuelo rasante del caza a 4 m: polvo con ritmo limitado.
	await _to_jet(4.0)
	gv3.low_flight_dust_count = 0
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(2.0)
	var dust_n: int = gv3.low_flight_dust_count
	Input.action_release(IN.MOVE_FORWARD)
	await _back_to_robot()
	var lights1: int = get_tree().root.find_children("*", "Light3D", true, false).size()
	_check("FX de vuelo: estelas del robot en boost aéreo, polvo rasante con ritmo limitado, se apagan al aterrizar y sin luces nuevas",
		owned >= 1 and owned <= 2 and after_land == 0 and dust_n >= 3 and dust_n <= 15 and lights1 <= lights0,
		"cintas en boost %d · tras aterrizar %d · polvo en 2 s %d · luces %d → %d" % [owned, after_land, dust_n, lights0, lights1])

# =====================================================================
# UI · escalado de ventana/resolución y alineación del puntero
# =====================================================================
## Tamaños de ventana a simular: 16:9 (720p, 1080p, 1440p, 4K), 1366×768,
## UltraWide 21:9 (2560×1080, 3440×1440) y una ventana pequeña redimensionada.
const UI_SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1920, 1080),
	Vector2i(2560, 1440), Vector2i(3840, 2160), Vector2i(2560, 1080), Vector2i(3440, 1440), Vector2i(1024, 640)]

func _pframes(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame

## Mueve el ratón "real" (coordenadas de ventana) sobre un punto del viewport.
func _mouse_to(p_vp: Vector2) -> void:
	var wp: Vector2 = get_tree().root.get_final_transform() * p_vp
	var mm := InputEventMouseMotion.new()
	mm.position = wp
	mm.global_position = wp
	Input.parse_input_event(mm)
	await _pframes(2)

func _hover_hits(c: Control) -> bool:
	var h: Control = get_tree().root.gui_get_hovered_control()
	return h != null and (h == c or c.is_ancestor_of(h))

func _interactive_controls(page: Node) -> Array[Control]:
	var out: Array[Control] = []
	for n: Node in page.find_children("*", "Control", true, false):
		var c := n as Control
		if not c.is_visible_in_tree() or c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		if (c is BaseButton and not (c as BaseButton).disabled) or c is Slider:
			out.append(c)
	return out

func _test_ui_resolution_math() -> void:
	# Ajuste al área útil: 1080p en un monitor 1080p con barra de título/tareas se reduce
	# conservando 16:9; UltraWide en monitor 16:9 conserva 21:9; cabe = igual.
	var f1: Vector2i = Settings.fit_resolution(Vector2i(1920, 1080), Vector2i(1920, 1010))
	var f2: Vector2i = Settings.fit_resolution(Vector2i(3440, 1440), Vector2i(2560, 1400))
	var f3: Vector2i = Settings.fit_resolution(Vector2i(1280, 720), Vector2i(2560, 1400))
	var fit_ok: bool = f1.y <= 1010 and absf(float(f1.x) / f1.y - 16.0 / 9.0) < 0.01 \
		and f2.x <= 2560 and absf(float(f2.x) / f2.y - 3440.0 / 1440.0) < 0.01 and f3 == Vector2i(1280, 720)
	# Lista según el monitor: 1080p no ofrece 1440p/4K/UWQHD; 4K ofrece todas menos UWQHD (3440 ≤ 3840 sí).
	var l1080: PackedInt32Array = Settings.available_resolutions(Vector2i(1920, 1080))
	var l4k: PackedInt32Array = Settings.available_resolutions(Vector2i(3840, 2160))
	var luw: PackedInt32Array = Settings.available_resolutions(Vector2i(3440, 1440))
	var list_ok: bool = l1080 == PackedInt32Array([0, 1, 2]) and l4k.size() == Settings.RESOLUTIONS.size() \
		and luw.has(6) and luw.has(5) and luw.has(3) and not luw.has(4)
	# Escala 3D: 1080p a pantalla completa en 4K = 0,5 de los píxeles por eje; en ventana no reduce dos veces.
	var e1: float = Settings.effective_3d_scale(1.0, Vector2i(1920, 1080), Vector2i(3840, 2160), true)
	var e2: float = Settings.effective_3d_scale(0.8, Vector2i(1920, 1080), Vector2i(1920, 1080), false)
	var e3: float = Settings.effective_3d_scale(1.0, Vector2i.ZERO, Vector2i(2560, 1440), true)
	var e4: float = Settings.effective_3d_scale(0.5, Vector2i(1280, 720), Vector2i(3840, 2160), true)
	var scale_ok: bool = is_equal_approx(e1, 0.5) and is_equal_approx(e2, 0.8) and is_equal_approx(e3, 1.0) and is_equal_approx(e4, 0.25)
	_check("UI: resolución ajustada al área útil, lista por monitor (16:9, 2K, 4K, 21:9) y escala 3D efectiva",
		fit_ok and list_ok and scale_ok, "ajuste %s %s %s · listas %s/%s/%s · escala %.2f %.2f %.2f %.2f" % [
			f1, f2, f3, l1080, l4k, luw, e1, e2, e3, e4])

func _test_ui_resolution_persist() -> void:
	var real_path: String = Settings.file_path
	var snap: Array = [Settings.window_mode, Settings.resolution_index, Settings.render_scale]
	Settings.file_path = "user://settings_ui_test.cfg"
	Settings.window_mode = Settings.WindowMode.FULLSCREEN
	Settings.resolution_index = 6
	var saved: bool = Settings.save_settings() == OK
	Settings.window_mode = Settings.WindowMode.WINDOWED
	Settings.resolution_index = 0
	var loaded: bool = Settings.load_settings() and Settings.window_mode == Settings.WindowMode.FULLSCREEN \
		and Settings.resolution_index == 6
	# Archivo antiguo (solo "fullscreen = true"): pasa a Sin bordes, que era lo que hacía.
	Settings.window_mode = Settings.WindowMode.WINDOWED
	Settings.resolution_index = 0
	var cf := ConfigFile.new()
	cf.set_value("display", "fullscreen", true)
	cf.save(Settings.file_path)
	var migrated: bool = Settings.load_settings() and Settings.window_mode == Settings.WindowMode.BORDERLESS \
		and Settings.resolution_index == 0
	# Aplicar: en ventana (headless) la escala 3D es la elegida, sin reducción doble.
	Settings.window_mode = Settings.WindowMode.WINDOWED
	Settings.resolution_index = 2
	Settings.render_scale = 0.85
	Settings.apply()
	var applied: bool = is_equal_approx(get_tree().root.scaling_3d_scale, 0.85)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings_ui_test.cfg"))
	Settings.file_path = real_path
	Settings.window_mode = snap[0]
	Settings.resolution_index = snap[1]
	Settings.render_scale = snap[2]
	Settings.apply()
	_check("UI: modo de ventana y resolución se guardan, migran desde el ajuste antiguo y se aplican",
		saved and loaded and migrated and applied, "guarda %s · carga %s · migra %s · aplica %s" % [saved, loaded, migrated, applied])

## Con el ratón real (coordenadas de ventana), el control que queda bajo el cursor es
## exactamente el que se ve en ese punto, en todos los tamaños y aspectos de ventana.
func _test_ui_pointer_alignment() -> void:
	var root: Window = get_tree().root
	var size0: Vector2i = root.size
	var pm := main.get_node("PauseMenu") as PauseMenu
	var hud := main.get_node("HUD") as HUD
	if hud.is_picker_open():
		hud._close_picker()
	pm.open()
	var tabs := (pm._pages["settings"] as Node).find_children("*", "TabContainer", true, false)[0] as TabContainer
	var tested: int = 0
	var misses: Array[String] = []
	var outside: Array[String] = []
	for sz: Vector2i in UI_SIZES:
		root.size = sz
		await _pframes(2)
		var vis: Rect2 = root.get_visible_rect()
		var pages: Array = [["main", -1]]
		for t: int in tabs.get_tab_count():
			pages.append(["settings", t])
		for pg: Array in pages:
			pm._show_page(String(pg[0]))
			if int(pg[1]) >= 0:
				tabs.current_tab = int(pg[1])
			await _pframes(2)
			for c: Control in _interactive_controls(pm._pages[String(pg[0])] as Node):
				var r: Rect2 = c.get_global_rect()
				if not vis.encloses(r):
					outside.append("%s@%s" % [c.name, sz])
					continue
				await _mouse_to(r.get_center())
				tested += 1
				if not _hover_hits(c):
					misses.append("%s/%s@%s" % [pg[0], (c as Control).get_class(), sz])
	pm._show_page("main")
	pm.close()
	root.size = size0
	await _pframes(2)
	_check("UI: el control bajo el ratón coincide con el visible (720p, 1080p, 1440p, 4K, 21:9, ventana pequeña)",
		tested > 60 and misses.is_empty() and outside.is_empty(),
		"probados %d · desfasados %s · fuera de pantalla %s" % [tested, misses.slice(0, 5), outside.slice(0, 5)])

## Toques convertidos en clics en la pausa (pantallas táctiles en PC y celulares):
## antes se inyectaban en coordenadas del viewport y el clic caía desplazado.
func _test_ui_touch_click_alignment() -> void:
	var root: Window = get_tree().root
	var size0: Vector2i = root.size
	var pm := main.get_node("PauseMenu") as PauseMenu
	var tc := main.find_child("TouchControls", true, false) as TouchControls
	pm.open()
	var probe := Button.new()
	probe.text = "PRUEBA"
	probe.size = Vector2(160, 60)
	var hits: Array[int] = [0]
	probe.pressed.connect(func() -> void: hits[0] += 1)
	pm.add_child(probe)
	var expected: int = 0
	var spots: Array[Vector2] = [Vector2(0.15, 0.2), Vector2(0.8, 0.75), Vector2(0.5, 0.9)]
	for sz: Vector2i in UI_SIZES:
		root.size = sz
		await _pframes(2)
		var vis: Rect2 = root.get_visible_rect()
		for f: Vector2 in spots:
			probe.position = vis.position + vis.size * f - probe.size * 0.5
			await _pframes(1)
			var at: Vector2 = probe.get_global_rect().get_center()
			for pressed: bool in [true, false]:
				var t := InputEventScreenTouch.new()
				t.index = 0
				t.pressed = pressed
				t.position = at
				tc._forward_to_gui(t)
				await _pframes(2)
			expected += 1
	probe.queue_free()
	pm.close()
	root.size = size0
	await _pframes(2)
	_check("UI: un toque en la pausa pulsa el botón que está debajo en todos los tamaños de ventana",
		hits[0] == expected, "pulsaciones %d de %d" % [hits[0], expected])

## Listas desplegables (OptionButton): el elemento resaltado es el que está bajo el ratón.
func _test_ui_popup_alignment() -> void:
	var root: Window = get_tree().root
	var size0: Vector2i = root.size
	var pm := main.get_node("PauseMenu") as PauseMenu
	pm.open()
	pm._show_page("settings")
	((pm._pages["settings"] as Node).find_children("*", "TabContainer", true, false)[0] as TabContainer).current_tab = 0
	await _pframes(2)
	# La lista de resolución: elegir con el ratón el último elemento visible.
	var opt: OptionButton = pm.resolution_option
	var res0: int = Settings.resolution_index
	var ok_count: int = 0
	var total: int = 0
	var detail: Array[String] = []
	for sz: Vector2i in [Vector2i(1920, 1080), Vector2i(3440, 1440), Vector2i(1280, 720), Vector2i(3840, 2160)]:
		root.size = sz
		await _pframes(2)
		opt.select(0)
		opt.show_popup()
		await _pframes(30)   # PopupMenu ignora clics durante un instante tras abrirse
		var pop: PopupMenu = opt.get_popup()
		var item: int = pop.item_count - 1
		var row_h: float = float(pop.size.y) / float(pop.item_count)
		var p_vp := Vector2(pop.position) + Vector2(pop.size.x * 0.5, row_h * (item + 0.5))
		await _mouse_to(p_vp)
		var wp: Vector2 = root.get_final_transform() * p_vp
		for pressed: bool in [true, false]:
			var mb := InputEventMouseButton.new()
			mb.button_index = MOUSE_BUTTON_LEFT
			mb.pressed = pressed
			mb.position = wp
			mb.global_position = wp
			mb.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
			Input.parse_input_event(mb)
			await _pframes(3)
		total += 1
		if opt.selected == item:
			ok_count += 1
		else:
			detail.append("%s→%d" % [sz, opt.selected])
		if pop.visible:
			pop.hide()
		await _pframes(1)
	Settings.set_resolution(res0)
	pm._show_page("main")
	pm.close()
	root.size = size0
	await _pframes(2)
	_check("UI: en las listas desplegables el clic elige el elemento bajo el ratón (16:9, 21:9, 720p, 4K)",
		opt != null and total > 0 and ok_count == total, "%d de %d · %s" % [ok_count, total, detail])

## Al cerrar la pausa y el hangar no queda ningún Control invisible capturando el ratón.
func _test_ui_no_blockers_after_close() -> void:
	var root: Window = get_tree().root
	var pm := main.get_node("PauseMenu") as PauseMenu
	var hud := main.get_node("HUD") as HUD
	pm.open()
	pm._show_page("settings")
	await _pframes(2)
	pm.close()
	hud.open_hangar_screen()
	await _pframes(3)
	hud.hangar_screen.close(true)
	await _pframes(3)
	var blockers: Array[String] = []
	var vis: Rect2 = root.get_visible_rect()
	for fx: float in [0.1, 0.3, 0.5, 0.7, 0.9]:
		for fy: float in [0.15, 0.5, 0.85]:
			await _mouse_to(vis.position + vis.size * Vector2(fx, fy))
			var h: Control = root.gui_get_hovered_control()
			if h == null:
				continue
			if pm.is_ancestor_of(h) or hud.hangar_screen.is_ancestor_of(h) or not h.is_visible_in_tree():
				blockers.append("%s@%.1f,%.1f" % [h.name, fx, fy])
	_check("UI: tras cerrar pausa y hangar ningún control oculto bloquea o desplaza el ratón",
		blockers.is_empty() and not pm.is_open() and not hud.hangar_screen.is_open(), "bloqueos %s" % [blockers])

# =====================================================================
# UI escalado · Fase B: perfiles de calidad (Bajo · Medio · Alto · Ultra)
# =====================================================================
## Lo que realmente aplica cada perfil, leído de la escena, el viewport y los pools.
func _quality_metrics() -> Dictionary:
	var sun := _arena().get_node("Sun") as DirectionalLight3D
	var env: Environment = (_arena().get_node("WorldEnvironment") as WorldEnvironment).environment
	var glow_n: int = 0
	if env.glow_enabled:
		for i: int in 7:
			if env.get_glow_level(i) > 0.0:
				glow_n += 1
	var splits: int = 0
	if sun.shadow_enabled:
		splits = {DirectionalLight3D.SHADOW_ORTHOGONAL: 1, DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS: 2,
			DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS: 4}[sun.directional_shadow_mode]
	var barrels: MultiMesh = _mm("Barrels")
	var vis: int = barrels.instance_count if barrels.visible_instance_count < 0 else barrels.visible_instance_count
	var prof: Dictionary = Settings.profile()
	return {
		"sombras": int(sun.shadow_enabled), "atlas": int(prof.shadow) if sun.shadow_enabled else 0,
		"distancia": sun.directional_shadow_max_distance if sun.shadow_enabled else 0.0, "cascadas": splits,
		"filtro": int(prof.filter), "ssao": int(prof.ssao_q) if env.ssao_enabled else 0, "glow": glow_n,
		"niebla": env.fog_density, "niebla_altura": env.fog_height_density, "escala3d": get_tree().root.scaling_3d_scale,
		"props": vis, "particulas": FX.particle_scale, "fx": FX.emitter_cap, "cintas": FXRibbons.ribbon_cap,
		"detalle_lod": 1.0 / get_tree().root.mesh_lod_threshold, "vista_enemigos": Settings.enemy_view_distance(),
	}

func _restore_quality(prev_q: int, prev_auto: bool, prev_scale: float) -> void:
	Settings.force_web_profile = false
	Settings.quality_auto = prev_auto
	Settings.quality = prev_q as Settings.Quality
	Settings.render_scale = prev_scale
	Settings.apply()

## Cada perfil aplica valores crecientes (nunca menores que el anterior) y distintos:
## sombras, cascadas, SSAO, glow, niebla, escala 3D, densidad y topes de FX/cintas.
func _test_calidad_profiles_increase() -> void:
	var prev: Array = [Settings.quality, Settings.quality_auto, Settings.render_scale]
	var rows: Array[Dictionary] = []
	for q: int in Settings.PROFILES.size():
		Settings.set_quality(q)
		rows.append(_quality_metrics())
	var decreasing: PackedStringArray = []
	var too_similar: PackedStringArray = []
	for i: int in range(1, rows.size()):
		var diff: int = 0
		for k: String in rows[i]:
			if float(rows[i][k]) < float(rows[i - 1][k]) - 0.0001:
				decreasing.append("%s %s<%s" % [k, Settings.PROFILES[i].name, Settings.PROFILES[i - 1].name])
			elif float(rows[i][k]) > float(rows[i - 1][k]) + 0.0001:
				diff += 1
		if diff < 4:
			too_similar.append("%s(%d)" % [Settings.PROFILES[i].name, diff])
	var low_no_shadows: bool = rows[0].sombras == 0
	var ultra: Dictionary = rows[3]
	var ultra_top: bool = ultra.cascadas == 4 and ultra.ssao == 3 and ultra.glow == 4 and ultra.atlas == 8192
	_restore_quality(prev[0], prev[1], prev[2])
	_check("Calidad: Bajo/Medio/Alto/Ultra aplican valores crecientes y medibles (Bajo sin sombras)",
		decreasing.is_empty() and too_similar.is_empty() and low_no_shadows and ultra_top and rows.size() == 4,
		"bajan %s · casi iguales %s · Bajo sin sombras %s · Ultra %s" % [decreasing, too_similar, low_no_shadows, ultra])

## Ultra se guarda y se carga; un cfg antiguo con calidad 0–2 queda igual (sin pasar
## a Auto) y un índice fuera de rango se acota. classify nunca elige Ultra.
func _test_calidad_ultra_persist() -> void:
	var real_path: String = Settings.file_path
	var prev: Array = [Settings.quality, Settings.quality_auto, Settings.render_scale]
	Settings.file_path = "user://settings_calidad_test.cfg"
	Settings.set_quality(Settings.Quality.ULTRA)
	Settings.save_settings()
	Settings.quality = Settings.Quality.LOW
	Settings.quality_auto = true
	var ultra_ok: bool = Settings.load_settings() and Settings.quality == Settings.Quality.ULTRA and not Settings.quality_auto
	var legacy: Array = []
	for q: int in 3:
		var cf := ConfigFile.new()
		cf.set_value("graphics", "quality", q)
		cf.save(Settings.file_path)
		Settings.quality = Settings.Quality.ULTRA
		Settings.quality_auto = true
		legacy.append(Settings.load_settings() and int(Settings.quality) == q and not Settings.quality_auto)
	var cf2 := ConfigFile.new()
	cf2.set_value("graphics", "quality", 9)
	cf2.save(Settings.file_path)
	var clamp_ok: bool = Settings.load_settings() and Settings.quality == Settings.Quality.ULTRA
	var auto_ultra: Array = []
	for c: Array in [[false, false, false, RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "NVIDIA GeForce RTX 4090"],
			[false, false, false, RenderingDevice.DEVICE_TYPE_OTHER, "AMD Radeon RX 7900 XTX"],
			[false, false, false, RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "Intel Arc Graphics"]]:
		if Settings.classify(c[0], c[1], c[2], c[3], c[4]).quality == Settings.Quality.ULTRA:
			auto_ultra.append(c[4])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Settings.file_path))
	Settings.file_path = real_path
	_restore_quality(prev[0], prev[1], prev[2])
	_check("Calidad: Ultra se guarda y carga; cfg antiguos 0–2 iguales; Auto nunca elige Ultra",
		ultra_ok and legacy == [true, true, true] and clamp_ok and auto_ultra.is_empty(),
		"Ultra %s · antiguos %s · acotado %s · auto→Ultra %s" % [ultra_ok, legacy, clamp_ok, auto_ultra])

## Web/móvil encima de Ultra: sin MSAA, destellos ni SSR, bilinear, sombras acotadas
## y menos densidad (props, partículas y proyectiles).
func _test_calidad_web_on_ultra() -> void:
	var prev: Array = [Settings.quality, Settings.quality_auto, Settings.render_scale]
	var env: Environment = (_arena().get_node("WorldEnvironment") as WorldEnvironment).environment
	var sun := _arena().get_node("Sun") as DirectionalLight3D
	var barrels: MultiMesh = _mm("Barrels")
	Settings.force_web_profile = true
	Settings.set_quality(Settings.Quality.ULTRA)
	var u: Dictionary = Settings.PROFILES[Settings.Quality.ULTRA]
	var prof: Dictionary = Settings.profile()
	var root: Window = get_tree().root
	# 12-24 (pedido del usuario: que la calidad se note): en PC web Ultra va a escala completa y con
	# bordes suavizados; en celular, sin MSAA.
	var pc_msaa: bool = root.msaa_3d == Viewport.MSAA_4X
	Settings.force_phone_profile = true
	Settings.apply()
	var phone_msaa: bool = root.msaa_3d == Viewport.MSAA_DISABLED
	Settings.force_phone_profile = false
	Settings.apply()
	var ok: bool = pc_msaa and phone_msaa and not FX.lights_enabled and not env.ssr_enabled \
		and root.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR and int(prof.shadow) <= 4096 \
		and sun.directional_shadow_mode != DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS \
		and barrels.visible_instance_count == int(barrels.instance_count * 0.8) \
		and is_equal_approx(FX.particle_scale, float(u.particles) * 0.8) \
		and Projectile.max_live_player == int(int(u.proj[0]) * 0.75) and is_equal_approx(Settings.render_scale, 1.0) \
		and String(prof.name) == "Ultra · Web"
	var detail: String = "msaa %d luces %s ssr %s modo %d atlas %d cortes %d bidones %d/%d part %.2f proj %d escala %.2f" % [
		root.msaa_3d, FX.lights_enabled, env.ssr_enabled, root.scaling_3d_mode, int(prof.shadow), sun.directional_shadow_mode,
		barrels.visible_instance_count, barrels.instance_count, FX.particle_scale, Projectile.max_live_player, Settings.render_scale]
	_restore_quality(prev[0], prev[1], prev[2])
	_check("Calidad: modificador Web/móvil sobre Ultra (sin destellos ni SSR, MSAA solo en PC; menos densidad)", ok, detail)

## Cambiar de perfil en caliente: no crea luces, no cambia pools ni colisiones, y solo
## la distancia de dibujo de enemigos queda marcada como pendiente de reinicio (también en la pausa).
func _test_calidad_hot_switch() -> void:
	var prev: Array = [Settings.quality, Settings.quality_auto, Settings.render_scale]
	var pm := main.get_node("PauseMenu") as PauseMenu
	var lights0: int = get_tree().current_scene.find_children("*", "Light3D", true, false).size()
	var fx0: int = FX._emitters.size()
	var rib := FXRibbons.instance()
	var rib0: int = rib.get_child_count()
	var fp0: String = _arena_fingerprint(_arena())
	var marks: Array = []
	for q: int in [3, 0, 2, 1, 3]:
		Settings.set_quality(q)
		var pend: PackedStringArray = Settings.pending_restart()
		# Todo se aplica en vivo: nada queda pendiente de reiniciar la escena.
		marks.append(pend.is_empty() and not pm.restart_hint.visible and not pm.restart_scene_btn.visible)
	var lights1: int = get_tree().current_scene.find_children("*", "Light3D", true, false).size()
	var fp1: String = _arena_fingerprint(_arena())
	var ui_ok: bool = pm.quality_option.item_count == 5 and pm.quality_option.get_item_text(4).begins_with("Ultra") \
		and pm.restart_scene_btn != null and pm.restart_scene_btn.pressed.is_connected(pm.restart_scene) \
		and is_equal_approx(pm.render_scale_slider.value, Settings.render_scale)
	_restore_quality(prev[0], prev[1], prev[2])
	_check("Calidad: cambio en caliente sin luces nuevas, pools ni colisiones distintas; nada requiere reinicio",
		lights1 == lights0 and FX._emitters.size() == fx0 and rib.get_child_count() == rib0 and rib0 == FXRibbons.MAX_RIBBONS \
			and fp0 == fp1 and not marks.has(false) and ui_ok,
		"luces %d→%d · emisores %d→%d · cintas %d→%d · colisiones iguales %s · marcas %s · UI %s" % [
			lights0, lights1, fx0, FX._emitters.size(), rib0, rib.get_child_count(), fp0 == fp1, marks, ui_ok])

## Topes de uso de FX/cintas por perfil: con Bajo, 30 efectos usan ≤ 20 emisores y
## solo 4 dueños obtienen cinta; el tamaño de los pools no cambia.
func _test_calidad_fx_caps() -> void:
	var prev: Array = [Settings.quality, Settings.quality_auto, Settings.render_scale]
	Settings.set_quality(Settings.Quality.LOW)
	var size0: int = FX._emitters.size()
	var used: Dictionary = {}
	for i: int in 30:
		var p: CPUParticles3D = FX._next_emitter()
		used[p.get_instance_id()] = true
	var size1: int = FX._emitters.size()
	var rib := FXRibbons.instance()
	FX.ribbon_clear_all()
	var owners: Array[Node] = []
	var granted: int = 0
	for i: int in 6:
		var o := Node.new()
		owners.append(o)
		rib.feed(o, 0, Vector3(i, 2, 0), 1.0, Color.WHITE, false)
		granted += rib.owned_count(o)
	FX.ribbon_clear_all()
	Settings.set_quality(Settings.Quality.ULTRA)
	var granted_ultra: int = 0
	for o: Node in owners:
		rib.feed(o, 0, Vector3(0, 2, 0), 1.0, Color.WHITE, false)
		granted_ultra += rib.owned_count(o)
	FX.ribbon_clear_all()
	for o: Node in owners:
		o.free()
	_restore_quality(prev[0], prev[1], prev[2])
	_check("Calidad: topes de uso de emisores y cintas por perfil sin cambiar los pools",
		used.size() <= 20 and size1 <= FX.MAX_EMITTERS and size1 >= size0 and granted == 4 and granted_ultra == 6 \
			and rib.get_child_count() == FXRibbons.MAX_RIBBONS,
		"emisores usados %d (pool %d→%d) · cintas Bajo %d · Ultra %d · pool cintas %d" % [
			used.size(), size0, size1, granted, granted_ultra, rib.get_child_count()])

## Reiniciar escena reaplica el perfil: una escena recién construida recibe sombras,
## cascadas, SSR y densidad del perfil vigente, fija lo pendiente y los zombis nuevos
## usan la distancia de dibujo del perfil.
func _test_calidad_restart_scene() -> void:
	var prev: Array = [Settings.quality, Settings.quality_auto, Settings.render_scale]
	Settings.set_quality(Settings.Quality.LOW)
	Settings.apply_to_scene(get_tree().current_scene)  # escena "construida" en Bajo
	Settings._scene_id = 0
	Settings.apply_to_scene(get_tree().current_scene)
	Settings.set_quality(Settings.Quality.ULTRA)
	var nothing_pending: bool = not Settings.needs_restart("enemy_view")
	var fresh := (load("res://scenes/arena/Arena.tscn") as PackedScene).instantiate()
	Settings.apply_to_scene(fresh)  # lo que hace la escena reconstruida al cargar
	var sun := fresh.find_child("Sun", true, false) as DirectionalLight3D
	var env: Environment = (fresh.find_child("WorldEnvironment", true, false) as WorldEnvironment).environment
	var mm: MultiMesh = (fresh.find_child("Barrels", true, false) as MultiMeshInstance3D).multimesh
	var reapplied: bool = sun.shadow_enabled and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS \
		and env.ssr_enabled and env.ssao_enabled and mm.visible_instance_count == -1
	var pending_after: bool = Settings.needs_restart("enemy_view")
	var z := Zombie.create(load("res://data/zombies/runner.tres") as ZombieData)
	var z_view: float = -1.0
	var live_view: float = 130.0
	if z != null:
		add_child(z)
		await _frames(1)
		var mi := z.find_children("*", "MeshInstance3D", true, false)
		z_view = (mi[0] as MeshInstance3D).visibility_range_end if not mi.is_empty() else -1.0
		Settings.set_quality(Settings.Quality.LOW)   # en vivo, sobre un zombi ya creado
		live_view = z._meshes[0].visibility_range_end
		z.queue_free()
	fresh.free()
	Settings._scene_id = 0
	_restore_quality(prev[0], prev[1], prev[2])
	_check("Calidad: Reiniciar escena reaplica el perfil y limpia lo pendiente",
		nothing_pending and reapplied and not pending_after and (z == null or is_equal_approx(z_view, 240.0)) and is_equal_approx(live_view, 130.0),
		"sin pendientes %s · reaplicado %s · pendiente después %s · zombi nuevo vista %.0f · en vivo %.0f" % [nothing_pending, reapplied, pending_after, z_view, live_view])

## Web y celular: resolución fija exacta, calidad manual intacta con el ajuste automático y
## escalas crecientes por perfil. Tras un cierre inesperado manda el modo seguro.
func _test_calidad_web_resolution() -> void:
	var prev: Array = [Settings.quality, Settings.quality_auto, Settings.render_scale]
	var g_step: int = Settings.governor.step
	var root: Window = get_tree().root
	var size0: Vector2i = root.size
	root.size = Vector2i(2340, 1080)
	Settings.force_web_profile = true
	var scales: Array = []
	for phone: bool in [false, true]:
		Settings.force_phone_profile = phone
		var row: PackedFloat32Array = []
		for q: int in 4:
			Settings.set_quality(q)
			row.append(root.scaling_3d_scale)
		scales.append(row)
	var grows: bool = true
	for row: PackedFloat32Array in scales:
		grows = grows and row[0] < row[1] - 0.05 and row[1] < row[2] - 0.05 and row[2] <= row[3]
	# Cuadros lentos: en automático baja la escala, con resolución fija no.
	Settings.set_quality(Settings.Quality.ULTRA)
	Settings.governor.step = 6
	Settings.apply()
	var dynamic: float = root.scaling_3d_scale
	var fx_kept: bool = is_equal_approx(FX.particle_scale, 1.25 * 0.8)
	Settings.set_res_height(720)
	Settings.governor.step = 6
	Settings.apply()
	var fixed: Vector2i = Settings.render_size()
	root.size = Vector2i(1600, 900)   # pantalla completa / giro: se recalcula sola
	await _pframes(2)
	var after_resize: Vector2i = Settings.render_size()
	Settings._safe_mode = true
	Settings.apply()
	var safe: bool = Settings.render_size().y < 720 and FX.particle_scale < 1.0
	Settings.set_quality_auto()
	Settings.governor.step = 6
	Settings.apply()
	var auto_trims: bool = Settings.governs_effects() and FX.particle_scale < float(Settings.PROFILES[Settings.quality].particles) * 0.8
	var opts: PackedInt32Array = Settings.available_heights(Vector2i(2340, 1080))
	Settings.res_height = Settings.RES_AUTO
	Settings.force_phone_profile = false
	Settings.governor.reset(g_step)
	root.size = size0
	_restore_quality(prev[0], prev[1], prev[2])
	await _pframes(1)
	_check("Calidad: en web y celular la resolución fija es exacta, lo manual se respeta y cada perfil sube la nitidez",
		grows and is_equal_approx(dynamic, 0.56) and fx_kept and fixed == Vector2i(1560, 720) and after_resize == Vector2i(1280, 720)
			and safe and auto_trims and opts == PackedInt32Array([0, -1, 900, 720, 540]),
		"escalas %s · dinámica %.2f · efectos %s · fija %s → %s · seguro %s · auto %s · opciones %s" % [scales, dynamic, fx_kept, fixed, after_resize, safe, auto_trims, opts])

## Menú: Pantalla y Gráficos dejan ver el juego, informan lo que se dibuja y no usan signos que la web no trae.
func _test_calidad_menu_live() -> void:
	var pm := main.get_node("PauseMenu") as PauseMenu
	pm.open()
	pm._show_page("settings")
	pm._tabs.current_tab = 1
	await _pframes(2)
	var clear: bool = pm._dim.color.a < 0.2 and pm._panel.get_global_rect().position.x < 60.0
	var info: bool = pm._live_labels[1].text.contains("sombras") and pm._live_labels[0].text.contains("Imagen 3D")
	pm._tabs.current_tab = 2
	await _pframes(2)
	var dark: bool = pm._dim.color.a > 0.5
	pm._touch_menu = true
	pm._on_tab_changed(0)
	var bigger: bool = pm._panel.scale.x > 1.3 and pm._panel.size.y * pm._panel.scale.y <= pm.get_viewport().get_visible_rect().size.y
	# Celular: la lista se elige con botones dentro del panel, no en una ventana aparte.
	var prev: Array = [Settings.quality, Settings.quality_auto, Settings.render_scale]
	pm._touch_lists()
	var cover := pm.quality_option.get_node("TouchList") as Button
	var covered: bool = cover.visible
	cover.pressed.emit()
	var picks: Array[Node] = pm._picker.find_children("*", "Button", true, false)
	(picks[4] as Button).pressed.emit()
	var picked: bool = picks.size() == 6 and Settings.quality == Settings.Quality.ULTRA and not Settings.quality_auto \
		and pm.quality_option.selected == 4 and pm._picker == null
	pm._touch_menu = false
	pm._touch_lists()
	covered = covered and not cover.visible
	pm._show_page("main")
	pm.close()
	_restore_quality(prev[0], prev[1], prev[2])
	var bad: PackedStringArray = []
	for n: Node in pm.find_children("*", "Button", true, false) + pm.find_children("*", "Label", true, false):
		for ch: String in "↻→▼▲◀▶⛶":
			if String(n.get("text")).contains(ch):
				bad.append(String(n.get("text")))
	_check("Calidad: Ajustes deja ver el juego, informa la imagen real, crece en celular, se elige con el dedo y sin signos rotos",
		clear and info and dark and bigger and covered and picked and bad.is_empty(), "elige %s · " % picked + "despejado %s · informa %s · oscuro %s · grande %s · signos %s" % [clear, info, dark, bigger, bad])

# =====================================================================
# Etapa Modelos M1+M2
# =====================================================================
## HullMesh: piezas cerradas con normales hacia afuera, tamaño respetado y caché.
func _test_modelos_hullmesh() -> void:
	var shapes: Array[ArrayMesh] = [
		HullMesh.shaped(Vector3(2.0, 1.5, 1.2), {"top": Vector2(0.7, 0.8)}),
		HullMesh.shaped(Vector3(1.2, 0.4, 2.0), {"top": Vector2(0.8, 0.8), "front": 0.5}),
		HullMesh.shaped(Vector3(1.0, 2.0, 1.0), {"top": Vector2(1.0, 0.4), "shift": Vector2(0.0, 0.3)}),
	]
	var outward: int = 0
	var total: int = 0
	for m: ArrayMesh in shapes:
		var arr: Array = m.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var c: Vector3 = m.get_aabb().get_center()
		for i: int in range(0, v.size(), 3):
			var cen: Vector3 = (v[i] + v[i + 1] + v[i + 2]) / 3.0
			total += 1
			if n[i].dot(cen - c) > -0.01:
				outward += 1
	var sz: Vector3 = shapes[0].get_aabb().size
	var size_ok: bool = absf(sz.y - 1.5) < 0.01 and sz.x > 1.9 and sz.x <= 2.0 and sz.z > 1.14 and sz.z <= 1.2  # la base conserva el tamaño
	var cached: bool = HullMesh.shaped(Vector3(2.0, 1.5, 1.2), {"top": Vector2(0.7, 0.8)}) == shapes[0]
	var lathe := HullMesh.lathe(PackedVector2Array([Vector2(0.3, -0.5), Vector2(0.5, 0.0), Vector2(0.3, 0.5)]), 12)
	var blob := HullMesh.blob(Vector3(1.0, 2.0, 1.0), 3, 0.12)
	var lathe_ok: bool = absf(lathe.get_aabb().size.y - 1.0) < 0.01 and absf(lathe.get_aabb().size.x - 1.0) < 0.05
	var blob_ok: bool = absf(blob.get_aabb().size.y - 2.0) < 0.05 and blob.get_aabb().size.x < 1.3
	_check("Modelos: HullMesh cierra piezas con normales hacia afuera, respeta el tamaño y usa caché",
		outward == total and size_ok and cached and lathe_ok and blob_ok,
		"normales afuera %d/%d · tamaño %s · caché %s · torneada %s · orgánica %s" % [outward, total, size_ok, cached, lathe_ok, blob_ok])

func _draws(n: Node) -> int:
	return MeshMerge.surface_count(n)

## Fusión por pivote: los 7 chasis bajan ≥ 55 % de llamadas de dibujo por forma, conservan
## el contrato de pivotes/anclajes y las piezas que el código busca por nombre.
func _test_modelos_merge_chassis() -> void:
	var worst: float = 0.0
	var detail: PackedStringArray = []
	var contract_ok: bool = true
	var names_ok: bool = true
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]:
		var d := _chassis(id)
		ChassisBuilder.merge_enabled = false
		var a := ChassisBuilder.build_visual(d)
		ChassisBuilder.merge_enabled = true
		var b := ChassisBuilder.build_visual(d)
		var ra: int = _draws(a.get_node("RobotForm"))
		var rb: int = _draws(b.get_node("RobotForm"))
		worst = maxf(worst, float(rb) / float(ra))
		detail.append("%s %d→%d" % [id, ra, rb])
		for pn: String in ["Pelvis", "Spine", "Neck", "Shoulder_L", "Elbow_R", "Knee_L", "Ankle_R", "WeaponMount_R",
				"Muzzle_Primary", "FootFX_L", "CameraTarget", "LockOnCenter"]:
			if b.find_child(pn, true, false) == null:
				contract_ok = false
		var mount := b.find_child("WeaponMount_R", true, false)
		if mount == null or (mount.get_node_or_null("Rifle") == null and mount.find_child("MinigunBarrels_R", true, false) == null):
			names_ok = false
		if _light_count(b) > 0:
			contract_ok = false
		a.free()
		b.free()
	var m9 := ChassisBuilder.build_visual(_chassis("m9_valkyr"))
	var vents: int = m9.find_children("BerserkVent_*", "Node3D", true, false).size()
	m9.free()
	_check("Modelos: fusión por pivote baja las llamadas de dibujo ≥ 55 % y conserva pivotes y piezas con nombre",
		worst <= 0.45 and contract_ok and names_ok and vents > 0,
		"peor %.2f · %s · contrato %s · nombres %s · respiraderos %d" % [worst, ", ".join(detail), contract_ok, names_ok, vents])

## Material único de casco: tabla por rol, restyle la actualiza y el calor/residuo llegan.
func _test_modelos_hull_material() -> void:
	await _reset_gv3()
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(2)
	var merged: MeshInstance3D = null
	for n: Node in gv3.visual.find_children("HullMerged", "MeshInstance3D", true, false):
		merged = n as MeshInstance3D
		break
	var sm: ShaderMaterial = merged.get_surface_override_material(0) as ShaderMaterial if merged != null else null
	var table_ok: bool = sm != null and bool(sm.get_shader_parameter(&"use_role_table")) \
		and (merged.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0) != 0
	var tracked: bool = sm != null and gv3._hull_materials.has(sm)
	var d := _chassis("gv3").duplicate() as ChassisData
	d.color_primary = Color(0.9, 0.1, 0.1)
	ChassisBuilder.restyle(gv3.visual, d)
	var cols: Array = sm.get_shader_parameter(&"role_colors") if sm != null else []
	var restyled: bool = not cols.is_empty() and (cols[0] as Color).is_equal_approx(Color(0.9, 0.1, 0.1))
	gv3._on_weapon_heat(80.0, false)
	var heat_ok: bool = sm != null and float(sm.get_shader_parameter(&"heat")) > 0.7
	gv3._on_weapon_heat(0.0, false)
	ChassisBuilder.restyle(gv3.visual, _chassis("gv3"))
	_check("Modelos: material de casco único con tabla por rol; restyle, calor y residuo lo alcanzan",
		table_ok and tracked and restyled and heat_ok,
		"tabla %s · seguido %s · restyle %s · calor %s" % [table_ok, tracked, restyled, heat_ok])

## Zombis: fusión de piel + hueso por pivote; placas del bruto y saco del escupidor quedan sueltos.
func _test_modelos_merge_zombies() -> void:
	var detail: PackedStringArray = []
	var worst: float = 0.0
	var parts_ok: bool = true
	for zid: String in ["runner", "spitter", "brute"]:
		var zd := load("res://data/zombies/%s.tres" % zid) as ZombieData
		Zombie.merge_enabled = false
		var a := Zombie.create(zd)
		add_child(a)
		Zombie.merge_enabled = true
		var b := Zombie.create(zd)
		add_child(b)
		await _frames(1)
		var da: int = _draws(a.get_node("Visual"))
		var db: int = _draws(b.get_node("Visual"))
		worst = maxf(worst, float(db) / float(da))
		detail.append("%s %d→%d" % [zid, da, db])
		if zid == "brute" and (b._plate_nodes.size() != 4 or b._plate_nodes.any(func(p: Node3D) -> bool: return not is_instance_valid(p))):
			parts_ok = false
		if zid == "spitter" and (b._sac == null or not is_instance_valid(b._sac)):
			parts_ok = false
		if b._meshes.is_empty() or b._meshes.any(func(m: MeshInstance3D) -> bool: return not is_instance_valid(m)):
			parts_ok = false
		a.queue_free()
		b.queue_free()
	await _frames(1)
	_check("Modelos: zombis fusionados por pivote (≤ 60 % de llamadas) con placas y saco intactos",
		worst <= 0.6 and parts_ok, "peor %.2f · %s · piezas %s" % [worst, ", ".join(detail), parts_ok])


## Enemigos de Blender: pivotes completos, presupuesto, pies en el suelo, heridas y placas.
func _test_enemy_models() -> void:
	var ok: bool = true
	var detail: PackedStringArray = []
	for spec: Array in [["runner", 14, 6500, 0], ["brute", 15, 10500, 4], ["spitter", 12, 7200, 0], ["guard", 12, 9000, 1], ["boss", 13, 16000, 0]]:
		var z := _spawn_zombie_off(String(spec[0]))
		await _frames(2)
		var miss: int = 0
		for n: String in ["Torso", "Head", "Jaw", "Shoulder_L", "Elbow_L", "Hip_L", "Knee_L", "Shoulder_R", "Elbow_R", "Hip_R", "Knee_R"]:
			miss += 0 if z._pivots.has(StringName(n)) else 1
		var draws: int = _draws(z.get_node("Visual"))
		var tris: int = 0
		for n: Node in z._visual.find_children("*", "MeshInstance3D", true, false):
			tris += ((n as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		# Marcha a punta de velocidad: el pie más bajo no flota ni se hunde.
		z._scale_var = 1.0
		z._visual.scale = Vector3.ONE
		z.velocity = Vector3.FORWARD * z.data.move_speed
		var worst: float = 0.0
		for i: int in 90:
			z._animate(1.0 / 60.0)
			if i % 6 != 0:
				continue
			var low: float = INF
			for sn: String in ["L", "R"]:
				var foot := z._pivots.get(StringName("Ankle_" + sn), z._pivots[StringName("Knee_" + sn)]) as Node3D
				var body := foot.get_node("Body") as MeshInstance3D
				for v: Vector3 in body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
					low = minf(low, (body.global_transform * v).y - z.global_position.y)
			worst = maxf(worst, absf(low))
		# Malherido y de vuelta al pool: cambia el material compartido, no crea uno por enemigo.
		var healthy: Material = z._body_meshes[0].material_override
		z.take_damage(z.data.max_health * (0.7 if spec[0] != "boss" else 0.7 / BossZombie.BODY_ARMOR), z.get_aim_point(), Vector3.ZERO, false, z.global_position + Vector3.BACK * 9.0)
		var hurt: bool = z._wounded and z._body_meshes[0].material_override != healthy
		z.deactivate()
		z.activate(z.global_position)
		var healed: bool = not z._wounded and z._body_meshes[0].material_override == healthy
		ok = ok and miss == 0 and draws <= int(spec[1]) and tris <= int(spec[2]) and z._plate_nodes.size() == int(spec[3]) and worst < 0.12 * z._ms and hurt and healed
		detail.append("%s: faltan %d · %d sup · %d tri · pie %.2f m · herida %s/%s" % [spec[0], miss, draws, tris, worst, hurt, healed])
		z.queue_free()
	await _frames(1)
	_check("Enemigos de Blender: pivotes, presupuesto, pies en el suelo, heridas y placas", ok, " | ".join(detail))

## Lo propio de cada uno: muro a plomo y manos en las asas, saco que revienta, rotores y partes del jefe.
func _test_enemy_models_own() -> void:
	var g := _spawn_zombie_off("guard")
	await _frames(2)
	g._visual.scale = Vector3.ONE
	g._scale_var = 1.0
	for i: int in 40:
		g._animate(1.0 / 60.0)
	var tilt: float = g._wall.global_basis.y.angle_to(Vector3.UP)
	var hand: Vector3 = (g._pivots[&"Elbow_R"] as Node3D).to_global(Vector3(0.0, -0.62, 0.0) * g._ms)
	var grip: Vector3 = g._wall.to_global(Vector3(0.52, 0.27, 0.32))   # la malla ya va escalada
	var off: float = Vector2(hand.y - grip.y, hand.z - grip.z).length() / g._ms
	g._break_plates()
	var wall_ok: bool = tilt < 0.03 and off < 0.15 and not g._wall.visible
	var s := _spawn_zombie_off("spitter")
	s.plates = 0.0
	var sac_on: bool = s._sac != null and s._sac.visible
	s._on_break(s.get_aim_point())
	var sac_ok: bool = sac_on and not s._sac.visible
	s.deactivate()
	s.activate(Vector3(0.0, 0.0, 60.0))
	sac_ok = sac_ok and s._sac.visible
	var d := _spawn_zombie_off("drone") as DroneZombie
	var r0: float = d._rotors[0].rotation.y
	d._animate(1.0 / 60.0)
	var tris: int = 0
	for n: Node in d._visual.find_children("*", "MeshInstance3D", true, false):
		tris += ((n as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var drone_ok: bool = d._rotors.size() == 2 and not is_equal_approx(r0, d._rotors[0].rotation.y) and _draws(d.get_node("Visual")) <= 5 and tris <= 5000
	var b := _spawn_zombie_off("boss") as BossZombie
	var boss_ok: bool = b.parts[&"sac"].hide_nodes == ([b._sac] as Array[Node3D]) and b.parts[&"helm"].hide_nodes.size() == 1
	b.attack = &"smash"
	b._set_state(Zombie.Z.WINDUP)
	for i: int in 60:
		b._animate(1.0 / 60.0)
	boss_ok = boss_ok and (b._pivots[&"Shoulder_R"] as Node3D).rotation.x > 2.4
	for z: Zombie in [g, s, d, b]:
		z.queue_free()
	await _frames(1)
	_check("Enemigos de Blender: muro del Escudero, saco del Escupidor, rotores de la Avispa y partes del Coloso", wall_ok and sac_ok and drone_ok and boss_ok,
		"muro %.2f rad, mano a %.2f %s · saco %s · avispa %d tri %s · coloso %s" % [tilt, off, wall_ok, sac_ok, tris, drone_ok, boss_ok])

func _spawn_zombie_off(id: String) -> Zombie:
	var z := Zombie.create(load("res://data/zombies/%s.tres" % id))
	main.add_child(z)
	z.activate(Vector3(0.0, 0.0, 60.0))
	z.set_physics_process(false)
	return z

# =====================================================================
# T1: transformación mecánica GV-3 y caza con superficies lisas
# =====================================================================
func _test_t1_loft_outward() -> void:
	var secs: Array = [ChassisBuilder._sec(-2.0, 0.1, 0.1), ChassisBuilder._sec(0.0, 0.8, 1.0, 0.0, 0.0, 3.0),
		ChassisBuilder._sec(2.0, 0.3, 0.4)]
	var meshes: Array[ArrayMesh] = [HullMesh.loft(secs, 16, 2)]
	# Ala izquierda: el eje decrece; la orientación de las caras debe seguir hacia fuera.
	var wing: Array = [ChassisBuilder._sec(-0.5, 1.5, 0.15, 0.0, 0.0, 2.6), ChassisBuilder._sec(-4.0, 0.5, 0.06, 1.5, 0.0, 2.4)]
	meshes.append(HullMesh.loft(wing, 12, 0))
	meshes.append(HullMesh.loft([ChassisBuilder._sec(0.0, 0.1, 0.8), ChassisBuilder._sec(1.5, 0.05, 0.4, 0.0, 0.4)], 10, 1))
	var outward: int = 0
	var total: int = 0
	for m: ArrayMesh in meshes:
		var arr: Array = m.surface_get_arrays(0)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for i: int in range(0, v.size(), 3):
			# Godot: cara frontal en sentido horario visto desde fuera → (b−a)×(c−a) apunta hacia dentro.
			var fn: Vector3 = (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
			var cen: Vector3 = (v[i] + v[i + 1] + v[i + 2]) / 3.0
			var axis_c: Vector3 = m.get_aabb().get_center()
			total += 1
			if fn.dot(cen - axis_c) <= 0.0:
				outward += 1
	var sz: Vector3 = meshes[0].get_aabb().size
	var cached: bool = HullMesh.loft(secs, 16, 2) == meshes[0]
	_check("T1: loft cierra fuselajes y alas con caras hacia fuera (eje creciente o decreciente) y usa caché",
		total > 0 and float(outward) / float(total) > 0.97 and absf(sz.z - 4.0) < 0.01 and absf(sz.x - 2.0) < 0.05 and cached,
		"caras hacia fuera %d/%d · tamaño %s" % [outward, total, str(sz)])

func _test_t1_jet_v2_contract() -> void:
	var d := _chassis("gv3")
	var v := ChassisBuilder.build_visual(d)
	var jet := v.get_node("JetForm") as Node3D
	var names_ok: bool = true
	var missing: PackedStringArray = []
	for n: String in ["Airframe", "JetThrusterFX_L", "JetThrusterFX_R", "JetWeaponMount_L", "JetWeaponMount_R",
			"JetMuzzle_L", "JetMuzzle_R", "JetGun", "Flame"]:
		if jet.find_child(n + "*", true, false) == null:
			names_ok = false
			missing.append(n)
	var wings: int = v.find_children("DeployWing_*", "Node3D", true, false).size()
	jet.visible = true
	var draws: int = _draws(jet)
	var aabb := AABB()
	for mi: Node in jet.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		aabb = aabb.merge(ModelLibrary.xform_to(m, jet) * m.get_aabb()) if aabb.size != Vector3.ZERO else ModelLibrary.xform_to(m, jet) * m.get_aabb()
	var other := ChassisBuilder.build_visual(_chassis("sr5"))
	var others_plain: bool = other.find_child("DeployWing_L", true, false) == null
	_check("T1: caza GV-3 liso conserva bocas, toberas y anclajes; alas plegadas solo en el GV-3",
		names_ok and wings == 2 and draws > 0 and draws <= 20 and aabb.size.z > 11.0 and aabb.size.x > 10.0 and others_plain,
		"faltan %s · alas %d · superficies %d · tamaño %s" % [str(missing), wings, draws, str(aabb.size)])
	v.free()
	other.free()

func _test_t1_fold_to_jet() -> void:
	await _reset_gv3()
	var has_fold: bool = gv3.fold_progress() >= 0.0
	var rig := gv3.robot_form.get_node("Rig") as Node3D
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.05)
	# La física ya es caza, pero el robot sigue a la vista plegándose.
	var jet_mode: bool = gv3.mode == MechaController.Mode.JET
	var mid_p: float = gv3.fold_progress()
	var mid_robot: bool = gv3.robot_form.visible
	var mid_pitch: float = rad_to_deg(rig.rotation.x)
	var wing := gv3.visual.find_child("DeployWing_L", true, false) as Node3D
	await _seconds(gv3.fold_duration)
	var done: bool = not gv3.is_folding() and gv3.fold_progress() == 1.0
	var shown_jet: bool = gv3.jet_form.visible and not gv3.robot_form.visible
	var rig_reset: bool = rig.rotation.length() < 0.001 and not wing.visible
	_check("T1: GV-3 se pliega por etapas (robot tumbado → caza) sin frenar el cambio de física",
		has_fold and jet_mode and mid_robot and mid_p > 0.3 and mid_p < 0.9 and mid_pitch < -30.0 and done and shown_jet and rig_reset,
		"física caza %s · plegado %.2f · robot visible %s · cabeceo %.0f° · final caza %s" % [jet_mode, mid_p, mid_robot, mid_pitch, shown_jet])

func _test_t1_fold_back_and_cancel() -> void:
	await _reset_gv3()
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + gv3.fold_duration + 0.1)
	await _tap(IN.TRANSFORM)
	await _frames(3)
	var unfolding: bool = gv3.is_folding() and gv3.fold_progress() < 1.0 and gv3.robot_form.visible == false
	await _seconds(gv3.fold_duration + 0.1)
	var rig := gv3.robot_form.get_node("Rig") as Node3D
	var robot_ok: bool = gv3.mode == MechaController.Mode.ROBOT and gv3.robot_form.visible and not gv3.jet_form.visible \
		and rig.rotation.length() < 0.001 and gv3.fold_progress() == 0.0
	# Reaparición a mitad del plegado: nada queda a medias.
	await _tap(IN.TRANSFORM)
	await _seconds(0.2)
	gv3.state_machine.transition_to(&"Idle")  # corta el estado Transform (termina en caza)
	gv3.complete_transform(MechaController.Mode.ROBOT)  # reaparición forzada en robot
	await _frames(2)
	var cancel_ok: bool = not gv3.is_folding() and gv3.robot_form.visible and not gv3.jet_form.visible and rig.rotation.length() < 0.001
	_check("T1: de caza a robot se despliega al revés y un cambio forzado cancela el plegado",
		unfolding and robot_ok and cancel_ok,
		"desplegando %s · robot final %s · cancelación %s" % [unfolding, robot_ok, cancel_ok])
	await _reset_gv3()

func _test_t1_gerwalk() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	var rig := gv3.robot_form.get_node("Rig") as Node3D
	await _tap(IN.GUARDIAN)
	await _seconds(gv3.transform_duration + gv3.fold_duration + 0.1)
	var nose := gv3.visual.find_child("FoldNose", true, false) as Node3D
	var wing := gv3.visual.find_child("DeployWing_R", true, false) as Node3D
	var hip := gv3.robot_form.find_child("Hip_L", true, false) as Node3D
	var pitch: float = rad_to_deg(rig.rotation.x)
	var gw_ok: bool = gv3.mode == MechaController.Mode.GUARDIAN and gv3.is_gerwalk() and gv3.gerwalk_progress() == 1.0 \
		and gv3.robot_form.visible and not gv3.jet_form.visible and nose.visible and wing.visible \
		and pitch < -70.0 and pitch > -85.0 and hip.rotation.x > 1.0
	# Se mantiene en vuelo (la pose no se pierde con la animación de cada cuadro).
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(0.6)
	Input.action_release(IN.MOVE_FORWARD)
	var held: bool = nose.visible and rad_to_deg(rig.rotation.x) < -70.0
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + gv3.fold_duration + 0.1)
	var back: bool = gv3.mode == MechaController.Mode.ROBOT and rig.rotation.length() < 0.001 and not nose.visible \
		and not wing.visible and gv3.gerwalk_progress() == 0.0
	_check("T1: guardián GV-3 tipo GERWALK (Robotech): morro, alas, piernas abajo; vuelve a robot de pie",
		gw_ok and held and back,
		"guardián %s · cabeceo %.0f° · cadera %.2f · mantiene %s · robot %s" % [gw_ok, pitch, hip.rotation.x, held, back])
	await _reset_gv3()


# =====================================================================
# T2: física de vehículos de tierra (marcha atrás, freno, dirección, suspensión)
# =====================================================================
var _t2_mask: int = -1

## Quita los zombis cercanos y el choque con enemigos (devuelve la máscara para restaurarla).
func _clear_track() -> int:
	for n: Node3D in EnemyRegistry.all(get_tree()):
		if n is Zombie:
			n.queue_free()
	await _frames(2)
	var m: int = gv3.collision_mask
	gv3.collision_mask = m & ~CollisionLayers.ENEMIES
	return m

func _end_ground_vehicle() -> void:
	if _t2_mask >= 0:
		gv3.collision_mask = _t2_mask
	await _reset_gv3()

func _ground_vehicle(id: String) -> void:
	# Pista despejada: fuera los zombis que dejaron otras pruebas (con mucha vida) delante.
	for n: Node3D in EnemyRegistry.all(get_tree()):
		if n is Zombie:
			n.queue_free()
	await _frames(2)
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	# Las oleadas siguen activas: sin choque con zombis durante la medición (se restaura al final).
	if _t2_mask < 0:
		_t2_mask = gv3.collision_mask
	gv3.collision_mask = _t2_mask & ~CollisionLayers.ENEMIES
	gv3.apply_chassis(_chassis(id))
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	_clear_build(gv3.get_node("Build") as BuildManager)
	await _frames(5)
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.transform_duration + 0.2)

func _v_fwd() -> float:
	var fwd := Vector3(-sin(gv3.facing_yaw), 0.0, -cos(gv3.facing_yaw))
	return Vector3(gv3.velocity.x, 0.0, gv3.velocity.z).dot(fwd)

func _test_t2_bicycle_model() -> void:
	var fwd_left: float = VehicleMode.yaw_rate(10.0, 0.3, 4.0)
	var rev_left: float = VehicleMode.yaw_rate(-10.0, 0.3, 4.0)
	var still: float = VehicleMode.yaw_rate(0.0, 0.5, 4.0)
	var long_wb: float = VehicleMode.yaw_rate(10.0, 0.3, 8.0)
	var lo: float = VehicleMode.steer_limit(0.0, 40.0, 36.0, 11.0)
	var hi: float = VehicleMode.steer_limit(40.0, 40.0, 36.0, 11.0)
	_check("T2: modelo de bicicleta (marcha atrás invierte el giro, parado no gira, más batalla gira menos, menos dirección a más velocidad)",
		fwd_left > 0.0 and rev_left < 0.0 and absf(fwd_left + rev_left) < 1e-5 and still == 0.0 and long_wb < fwd_left and lo > hi * 3.0,
		"adelante %.2f · atrás %.2f · parado %.2f · batalla larga %.2f · dirección %.0f°→%.0f°" % [fwd_left, rev_left, still, long_wb, rad_to_deg(lo), rad_to_deg(hi)])

func _test_t2_brake_then_reverse() -> void:
	await _ground_vehicle("m9_valkyr")
	var st_ok: bool = gv3.state_machine.current_name() == &"VehicleMode"
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(1.5)
	Input.action_release(IN.MOVE_FORWARD)
	var v0: float = _v_fwd()
	var yaw0: float = gv3.facing_yaw
	Input.action_press(IN.MOVE_BACK)
	var braked: bool = false
	var min_v: float = v0
	var t: float = 0.0
	while t < 3.5:
		await _frames(1)
		t += 1.0 / 60.0
		if _v_fwd() > 1.0 and gv3.vehicle_braking:
			braked = true
		min_v = minf(min_v, _v_fwd())
	var reversing: bool = gv3.vehicle_reversing
	Input.action_release(IN.MOVE_BACK)
	var rev_top: float = gv3.vehicle_speed * gv3.vehicle_reverse_ratio
	var turned: float = absf(rad_to_deg(angle_difference(yaw0, gv3.facing_yaw)))
	await _seconds(2.5)
	var rolled_stop: bool = absf(_v_fwd()) < 2.0
	_check("T2: atrás del stick = frena y luego MARCHA ATRÁS (sin dar la vuelta), y sin acelerar se detiene",
		st_ok and v0 > 10.0 and braked and min_v < -3.0 and min_v > -rev_top - 1.0 and reversing and turned < 25.0 and rolled_stop,
		"vel. %.1f → %.1f m/s (tope atrás %.1f) · frenó %s · marcha atrás %s · giro %.0f° · se detiene %s" % [v0, min_v, rev_top, braked, reversing, turned, rolled_stop])
	await _end_ground_vehicle()

func _test_t2_reverse_steering() -> void:
	await _ground_vehicle("m9_valkyr")
	# Atrás + derecha: la cola debe ir hacia la derecha de la cámara (dirección invertida).
	var target: Vector3 = (gv3.camera_rig.get_yaw_basis() * Vector3(1.0, 0.0, 1.0)).normalized()
	var rear0 := Vector3(sin(gv3.facing_yaw), 0.0, cos(gv3.facing_yaw))
	var a0: float = rad_to_deg(rear0.angle_to(target))
	Input.action_press(IN.MOVE_BACK)
	Input.action_press(IN.MOVE_RIGHT)
	var yaw_r0: float = gv3.facing_yaw
	await _seconds(0.5)
	var steer_rev: float = gv3.vehicle_steer
	var dyaw_rev: float = angle_difference(yaw_r0, gv3.facing_yaw)
	var front: int = 0
	for w: Node3D in gv3._wheels:
		if absf(w.rotation.y) > 0.05:
			front += 1
	await _seconds(1.1)
	var rear1 := Vector3(sin(gv3.facing_yaw), 0.0, cos(gv3.facing_yaw))
	var a1: float = rad_to_deg(rear1.angle_to(target))
	var rev: bool = _v_fwd() < -1.0
	Input.action_release(IN.MOVE_BACK)
	Input.action_release(IN.MOVE_RIGHT)
	await _seconds(3.0)   # hasta detenerse: antes lo paraba el muro de z = 120, que ya no está
	# Adelante + derecha: la dirección va al lado contrario que en marcha atrás.
	var yaw_f0: float = gv3.facing_yaw
	Input.action_press(IN.MOVE_FORWARD)
	Input.action_press(IN.MOVE_RIGHT)
	await _seconds(0.5)
	var steer_fwd: float = gv3.vehicle_steer
	var dyaw_fwd: float = angle_difference(yaw_f0, gv3.facing_yaw)
	Input.action_release(IN.MOVE_FORWARD)
	Input.action_release(IN.MOVE_RIGHT)
	# Como un auto real: volante al mismo lado (derecha), pero en marcha atrás la carrocería gira al revés.
	_check("T2: en marcha atrás la cola va hacia donde apuntas: volante al mismo lado, giro de la carrocería invertido",
		rev and a1 < a0 - 15.0 and front == 2 and steer_rev * steer_fwd > 0.0 and dyaw_rev * dyaw_fwd < 0.0,
		"ángulo cola→objetivo %.0f° → %.0f° · ruedas que giran %d · volante atrás %.2f / adelante %.2f · giro %.2f / %.2f rad" % [a0, a1, front, steer_rev, steer_fwd, dyaw_rev, dyaw_fwd])
	await _end_ground_vehicle()

func _test_t2_suspension_landing() -> void:
	await _ground_vehicle("titan_v")
	var frame := gv3.get_pivot(&"Airframe")
	var base: float = gv3._airframe_base_y
	gv3.global_position += Vector3(0.0, 7.0, 0.0)
	gv3.velocity = Vector3.ZERO
	var dip: float = 0.0
	for i: int in 120:
		await _frames(1)
		dip = minf(dip, frame.position.y - base)
	await _seconds(1.5)
	var settled: float = absf(frame.position.y - base)
	Input.action_press(IN.MOVE_FORWARD)
	var pitch_up: float = 0.0
	for i: int in 30:
		await _frames(1)
		pitch_up = maxf(pitch_up, gv3._susp_pitch)
	Input.action_release(IN.MOVE_FORWARD)
	_check("T2: suspensión: al aterrizar la carrocería se hunde y vuelve; al acelerar levanta el morro",
		dip < -0.08 and settled < 0.06 and pitch_up > deg_to_rad(0.8),
		"hundimiento %.2f m · reposo %.3f m · morro %.1f°" % [dip, settled, rad_to_deg(pitch_up)])
	await _end_ground_vehicle()

func _test_t2_tracks_pivot() -> void:
	await _ground_vehicle("titan01")
	var yaw0: float = gv3.facing_yaw
	Input.action_press(IN.MOVE_RIGHT)
	await _seconds(1.2)
	Input.action_release(IN.MOVE_RIGHT)
	var turned: float = absf(rad_to_deg(angle_difference(yaw0, gv3.facing_yaw)))
	var no_steer_wheels: bool = true
	for w: Node3D in gv3._wheels:
		if absf(w.rotation.y) > 0.01:
			no_steer_wheels = false
	_check("T2: el acorazado de orugas pivota sobre sí mismo a poca velocidad (sin ruedas que doblen)",
		turned > 20.0 and no_steer_wheels,
		"giro %.0f° · ruedas sin dirección %s" % [turned, no_steer_wheels])
	await _end_ground_vehicle()


# =====================================================================
# T3: armadura redondeada en todos los chasis
# =====================================================================
func _test_t3_armor() -> void:
	var sizes: Array[Vector3] = [Vector3(2.0, 1.5, 1.2), Vector3(0.6, 2.4, 0.8), Vector3(3.0, 0.4, 2.0)]
	var size_ok: bool = true
	var inward: int = 0
	var total: int = 0
	for sz: Vector3 in sizes:
		var m := HullMesh.armor(sz)
		var a: Vector3 = m.get_aabb().size
		if absf(a.x - sz.x) > 0.02 or absf(a.y - sz.y) > 0.02 or absf(a.z - sz.z) > 0.02:
			size_ok = false
		var v: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var c: Vector3 = m.get_aabb().get_center()
		for i: int in range(0, v.size(), 3):
			total += 1
			if (v[i + 1] - v[i]).cross(v[i + 2] - v[i]).dot((v[i] + v[i + 1] + v[i + 2]) / 3.0 - c) <= 0.0:
				inward += 1
	var shaped := HullMesh.armor(Vector3(2.0, 1.5, 1.2), {"top": Vector2(0.7, 0.8), "shift": Vector2(0.0, 0.2)})
	var taper_ok: bool = shaped.get_aabb().size.y > 1.49 and shaped != HullMesh.armor(Vector3(2.0, 1.5, 1.2))
	# Todos los chasis siguen construyéndose con la misma cantidad de llamadas de dibujo por forma.
	var draws_ok: bool = true
	var detail: PackedStringArray = []
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]:
		ChassisBuilder.smooth_armor = false
		var a := ChassisBuilder.build_visual(_chassis(id))
		ChassisBuilder.smooth_armor = true
		var b := ChassisBuilder.build_visual(_chassis(id))
		var da: int = _draws(a.get_node("RobotForm"))
		var db: int = _draws(b.get_node("RobotForm"))
		if db > da:
			draws_ok = false
		detail.append("%s %d→%d" % [id, da, db])
		a.free()
		b.free()
	_check("T3: armadura redondeada (caja superelíptica) respeta el tamaño, caras hacia fuera y no sube las llamadas de dibujo",
		size_ok and float(inward) / float(maxi(total, 1)) > 0.97 and taper_ok and draws_ok,
		"tamaño %s · caras %d/%d · cónica %s · %s" % [size_ok, inward, total, taper_ok, ", ".join(detail)])


# =====================================================================
# T4: volúmenes esculpidos y transformación por piezas en todos los chasis
# =====================================================================
func _test_t4_sculpt() -> void:
	var sz := Vector3(1.0, 1.6, 1.15)
	var sc: Array = ChassisBuilder.SCULPT["Thigh"]
	var m := HullMesh.limb(sz, sc[1], float(sc[0]))
	var a: Vector3 = m.get_aabb().size
	var size_ok: bool = absf(a.x - sz.x) < 0.03 and absf(a.y - sz.y) < 0.01 and absf(a.z - sz.z) < 0.08
	var v := ChassisBuilder.build_visual(_chassis("titan_v"))
	ChassisBuilder.merge_enabled = false
	var raw := ChassisBuilder.build_visual(_chassis("titan_v"))
	ChassisBuilder.merge_enabled = true
	var thigh := raw.find_child("Thigh", true, false) as MeshInstance3D
	var sculpted: bool = thigh != null and thigh.mesh is ArrayMesh and thigh.mesh.get_aabb().size.y > 0.0 \
		and (thigh.mesh as ArrayMesh).surface_get_array_len(0) > 200
	_check("T4: muslos, piernas, brazos, pecho y hombreras esculpidos (no cajas) respetando el tamaño, en todos los chasis",
		size_ok and sculpted,
		"tamaño %s (%s) · muslo esculpido %s" % [size_ok, str(a), sculpted])
	v.free()
	raw.free()

func _test_t4_fold_all_chassis() -> void:
	var styles: PackedStringArray = []
	var ok: bool = true
	var expect: Dictionary = {"gv3": &"air", "sr5": &"rider", "titan_v": &"crouch", "titan01": &"crouch",
		"ignis01": &"air", "kage_pyro": &"air", "m9_valkyr": &"crouch"}
	for id: String in expect:
		var d := _chassis(id)
		var v := ChassisBuilder.build_visual(d)
		var frame := v.find_child("Airframe", true, false) as Node3D
		var f := TransformFold.create(v, d.height, frame.position.y, d.vehicle)
		var st: StringName = f.style if f != null else &"-"
		styles.append("%s %s" % [id, st])
		if f == null or st != expect[id] or (f.has_gerwalk() != (id == "gv3")):
			ok = false
		elif f != null:
			f.apply(0.5)
			var rig := v.get_node("RobotForm/Rig") as Node3D
			if rig.rotation.x > -0.3:
				ok = false
			f.apply(1.0)
			if v.get_node("RobotForm").visible or not v.get_node("JetForm").visible:
				ok = false
		v.free()
	_check("T4: los 7 chasis con vehículo se pliegan por piezas (caza, moto, transporte); solo el GV-3 tiene guardián GERWALK",
		ok, ", ".join(styles))

func _test_t4_bike_fold_ingame() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	gv3.apply_chassis(_chassis("sr5"))
	_clear_build(gv3.get_node("Build") as BuildManager)
	await _frames(5)
	await _tap(IN.TRANSFORM)
	await _seconds(0.2)
	var mid: bool = gv3.is_folding() and gv3.robot_form.visible and not gv3.jet_form.visible
	await _seconds(gv3.fold_duration + 0.2)
	var done: bool = not gv3.is_folding() and gv3.jet_form.visible and not gv3.robot_form.visible \
		and gv3.state_machine.current_name() == &"VehicleMode"
	await _tap(IN.TRANSFORM)
	await _seconds(gv3.fold_duration + 0.3)
	var back: bool = gv3.mode == MechaController.Mode.ROBOT and gv3.robot_form.visible and not gv3.jet_form.visible
	await _m9()
	await _tap(IN.GUARDIAN)
	await _seconds(gv3.transform_duration + 0.3)
	var heli_ok: bool = gv3.is_heli_form() and not gv3.is_gerwalk()
	gv3.apply_chassis(_chassis("gv3"))
	_check("T4: SR-5 se pliega en moto en partida y vuelve; el M-9 sigue con su helicóptero",
		mid and done and back and heli_ok,
		"plegando %s · moto %s · robot %s · heli M-9 %s" % [mid, done, back, heli_ok])
	await _reset_gv3()

# =====================================================================
# N1 · Multijugador (anfitrión-jugador, ENet). Sin red real: se prueban el
# códec, la entrada remota, el mecha del invitado y los títeres del cliente.
# La prueba con dos procesos está en tools/net_smoke.sh.
# =====================================================================
func _red_packet(seq: int, held: int, counters: PackedByteArray, mv: Vector2, yaw: float = 0.0) -> Array:
	return [seq, held, counters, mv.x, mv.y, yaw, 0.0, 0]

func _test_red_codec() -> void:
	var s: Dictionary = {"tick": 123, "phase": 1, "wave": 4, "score": 98765, "kills": 321, "time_left": 7.5, "alive": 36}
	var ms: Array = []
	for i: int in 4:
		ms.append({"slot": i, "alive": i != 2, "on_floor": true, "aiming": i == 1, "melee": i == 3, "transforming": i == 0,
			"mode": i % 3, "to_mode": 1, "blend": 0.5, "pos": Vector3(10.25 * i, 3.5, -40.75), "vel": Vector3(1.5, -2.0, 30.0),
			"yaw": 1.25, "cam_yaw": -7.5, "cam_pitch": -0.3, "hp": 987.5, "hp_max": 1200.0, "en": 55.0, "en_max": 100.0,
			"burst": 40.0, "heat": 63.0, "overheated": i == 1, "melee_t": 0.4, "sweep": -1, "spin": 3.0, "lock": 77,
			"thrust": 0.8, "state": &"FlightMode"})
	s.mechas = ms
	var zs: Array = []
	for i: int in 36:
		zs.append({"id": 1000 + i, "type": i % 3, "state": i % 7, "plates": i % 2 == 0, "broken": i == 5,
			"pos": Vector3(-120.0 + i * 6.0, 0.5, 90.0 - i), "yaw": 2.0, "vel": Vector3(4.0, 0.0, -3.0), "hp": 0.5, "brk": 0.25})
	s.zombies = zs
	var ps: Array = []
	for i: int in 10:
		ps.append({"id": 500 + i, "kind": i % 3, "rarity": i % 3, "pos": Vector3(i, 2.0, -i)})
	s.pickups = ps
	var bytes: PackedByteArray = NetCodec.encode(s)
	var d: Dictionary = NetCodec.decode(bytes)
	var m1: Dictionary = d.mechas[1]
	var z5: Dictionary = d.zombies[5]
	var ok_head: bool = d.tick == 123 and d.wave == 4 and d.score == 98765 and d.kills == 321 and d.alive == 36 and is_equal_approx(d.time_left, 7.5)
	var ok_mecha: bool = d.mechas.size() == 4 and m1.slot == 1 and m1.aiming and m1.overheated and not m1.melee \
		and (m1.pos as Vector3).is_equal_approx(Vector3(10.25, 3.5, -40.75)) and absf(m1.hp - 987.5) < 0.01 \
		and m1.lock == 77 and m1.state == &"FlightMode" and m1.sweep == -1 and not (d.mechas[2] as Dictionary).alive
	var ok_z: bool = d.zombies.size() == 36 and z5.id == 1005 and z5.broken and z5.state == 5 \
		and (z5.pos as Vector3).distance_to(Vector3(-90.0, 0.5, 85.0)) < 0.1 and absf(angle_difference(z5.yaw, 2.0)) < 0.03 \
		and absf(z5.hp - 0.5) < 0.01
	var ok_p: bool = d.pickups.size() == 10 and (d.pickups[3] as Dictionary).id == 503
	_check("Red: la instantánea (4 mechas, 36 zombis, 10 botines) se codifica y decodifica bien y cabe en un paquete UDP",
		ok_head and ok_mecha and ok_z and ok_p and bytes.size() < 1300,
		"cabecera %s · mechas %s · zombis %s · botín %s · %d bytes" % [ok_head, ok_mecha, ok_z, ok_p, bytes.size()])

func _test_red_input_edges() -> void:
	var ni := NetInput.new(1)
	var c := PackedByteArray()
	c.resize(NetInput.BUTTONS.size())
	ni.apply_packet(_red_packet(1, 0, c.duplicate(), Vector2(0.0, -1.0)))
	await _frames(1)
	var none: bool = not ni.just_pressed(&"melee")
	var fire_bit: int = 1 << NetInput.BUTTONS.find(&"fire_primary")
	var mi: int = NetInput.BUTTONS.find(&"melee")
	c[mi] = 1
	ni.apply_packet(_red_packet(2, fire_bit, c.duplicate(), Vector2(0.0, -1.0)))
	await _frames(1)
	var jp1: bool = ni.just_pressed(&"melee") and ni.pressed(&"fire_primary") and ni.move_vector().y < -0.9
	await _frames(1)
	var jp2: bool = ni.just_pressed(&"melee")   # mismo contador: ya no es flanco
	# Un paquete viejo (seq 1) se descarta; un toque perdido igual se nota en el contador.
	var old_ok: bool = not ni.apply_packet(_red_packet(1, 0, c.duplicate(), Vector2.ZERO))
	c[mi] = 2
	ni.apply_packet(_red_packet(4, 0, c.duplicate(), Vector2.ZERO))
	await _frames(1)
	var late: bool = ni.just_pressed(&"melee") and not ni.pressed(&"fire_primary")
	# Doble toque de correr en un mismo paquete = dash.
	var si: int = NetInput.BUTTONS.find(&"sprint")
	c[si] = 2
	ni.apply_packet(_red_packet(5, 0, c.duplicate(), Vector2.ZERO))
	await _frames(1)
	var dash: bool = ni.just_pressed(&"quick_boost")
	_check("Red: la entrada remota detecta cada pulsación una sola vez (aunque se pierdan paquetes), descarta paquetes viejos y el doble toque = dash",
		none and jp1 and not jp2 and old_ok and late and dash,
		"inicio %s · toque %s · repetido %s · viejo descartado %s · toque tardío %s · dash %s" % [none, jp1, jp2, old_ok, late, dash])

func _test_red_host_remote_mecha() -> void:
	await _reset_gv3(Vector3(-60.0, 0.0, 95.0))
	var ng := NetGame.new()
	ng.name = "NetGameTest"
	main.add_child(ng)
	ng.setup(main, true, false)
	var hooked: bool = Projectile.net_hook.is_valid()
	var rm: MechaController = ng.host_spawn_remote(1)
	await _frames(5)
	rm.global_position = Vector3(-40.0, 0.0, 95.0)
	rm.reset_physics_interpolation()
	await _frames(5)
	var cam := rm.get_node("CameraRig/Pitch/SpringArm3D/Camera3D") as Camera3D
	var own_cam := gv3.get_node("CameraRig/Pitch/SpringArm3D/Camera3D") as Camera3D
	var setup_ok: bool = rm.is_in_group(&"player") and rm.player_index == 1 and rm.input is NetInput \
		and rm.camera_rig.remote_control and not cam.current and own_cam.current
	var c := PackedByteArray()
	c.resize(NetInput.BUTTONS.size())
	var start: Vector3 = rm.global_position
	for i: int in 60:
		ng.host_apply_input(1, _red_packet(i + 1, 0, c, Vector2(0.0, -1.0), 0.0))
		ng._host_physics()
		await _frames(1)
	var moved: float = start.z - rm.global_position.z
	# Transformar desde la red (contador de "transform").
	c[NetInput.BUTTONS.find(&"transform")] = 1
	ng.host_apply_input(1, _red_packet(100, 0, c, Vector2.ZERO, 0.0))
	ng._host_physics()
	await _seconds(rm.transform_duration + rm.fold_duration + 0.3)
	var jet: bool = rm.mode == MechaController.Mode.JET
	var snap: Dictionary = NetCodec.decode(NetCodec.encode(ng.build_snapshot()))
	var in_snap: bool = snap.mechas.size() == 2 and (snap.mechas as Array).any(func(m: Dictionary) -> bool: return m.slot == 1 and m.mode == 1)
	ng.host_remove_peer(0, 1)
	await _frames(2)
	var removed: bool = not is_instance_valid(rm) or rm.is_queued_for_deletion()
	ng.queue_free()
	await _frames(2)
	var unhooked: bool = not Projectile.net_hook.is_valid()
	_check("Red: el anfitrión crea el mecha del invitado (cámara propia sin robar la vista), lo mueve y transforma con la entrada remota, lo manda en la instantánea y lo quita al salir",
		setup_ok and hooked and moved > 6.0 and jet and in_snap and removed and unhooked,
		"armado %s · gancho %s · avanzó %.1f m · caza %s · en instantánea %s · quitado %s · gancho limpio %s" % [setup_ok, hooked, moved, jet, in_snap, removed, unhooked])
	await _reset_gv3()

func _test_red_client_puppets() -> void:
	var ng := NetGame.new()
	ng.name = "NetGameClientTest"
	ng.scene = main
	main.add_child(ng)
	ng._load_zombie_types()
	var prev_slot: int = NetSession.local_slot
	NetSession.local_slot = 3
	var runner_t: int = ng._zombie_types.find(&"runner")
	var mpos := Vector3(-40.0, 0.0, 100.0)
	var zpos := Vector3(-30.0, 0.0, 100.0)
	var mrec: Dictionary = {"slot": 1, "alive": true, "on_floor": true, "aiming": false, "melee": false, "transforming": false,
		"mode": 0, "to_mode": 0, "blend": 0.0, "pos": mpos, "vel": Vector3.ZERO, "yaw": 0.5, "cam_yaw": 0.0, "cam_pitch": 0.0,
		"hp": 1200.0, "hp_max": 1200.0, "en": 100.0, "en_max": 100.0, "burst": 0.0, "heat": 0.0, "overheated": false,
		"melee_t": 0.0, "sweep": 1, "spin": 0.0, "lock": 0, "thrust": 0.0, "state": &"Idle"}
	var zrec: Dictionary = {"id": 4242, "type": runner_t, "state": 0, "plates": false, "broken": false, "pos": zpos,
		"yaw": 0.0, "vel": Vector3.ZERO, "hp": 1.0, "brk": 0.0}
	var prec: Dictionary = {"id": 9, "kind": 1, "rarity": 0, "pos": Vector3(-35.0, 2.0, 100.0)}
	var snap: Dictionary = {"tick": 1, "phase": 1, "wave": 1, "score": 0, "kills": 0, "time_left": 0.0, "alive": 1,
		"mechas": [mrec], "zombies": [zrec], "pickups": [prec]}
	ng.client_apply_snapshot(snap)
	await _frames(20)
	var pm: MechaController = ng.mechas.get(1)
	var pz: Zombie = ng.zombie_puppets.get(4242)
	var pk: PartPickup = ng.pickup_puppets.get(9)
	var placed: bool = pm != null and pm.net_puppet and pm.player_index != 0 and pm.global_position.distance_to(mpos) < 1.0 \
		and pz != null and pz.net_puppet and pz.global_position.distance_to(zpos) < 0.5 and pk != null and pk.net_puppet
	var hp_before: float = pz.health if pz != null else 0.0
	if pz != null:
		pz.take_damage(500.0, pz.global_position, Vector3.ZERO, true)
	var no_damage: bool = pz != null and pz.active and is_equal_approx(pz.health, hp_before)
	# El anfitrión transforma ese mecha: el títere lo reproduce con su propio reloj.
	var t2: Dictionary = mrec.duplicate()
	t2.transforming = true
	t2.to_mode = 1
	t2.pos = mpos + Vector3(0.0, 0.0, -6.0)
	t2.vel = Vector3(0.0, 0.0, -20.0)
	snap.mechas = [t2]
	snap.zombies = []    # el zombi murió en el anfitrión
	snap.pickups = []    # y alguien recogió el botín
	ng.client_apply_snapshot(snap)
	await _frames(3)
	var dying: bool = pz != null and pz.dying
	await _seconds(pm.transform_duration + pm.fold_duration + 0.3)
	var jet: bool = pm.mode == MechaController.Mode.JET
	var gone: bool = pz != null and pz.is_free() and not is_instance_valid(pk)
	ng.queue_free()
	if pm != null:
		pm.queue_free()
	NetSession.local_slot = prev_slot
	await _frames(2)
	_check("Red: en el cliente el mecha, el zombi y el botín son títeres que siguen la instantánea, no reciben daño, se transforman y desaparecen cuando el anfitrión lo dice",
		placed and no_damage and dying and jet and gone,
		"ubicados %s · sin daño %s · muere %s · caza %s · retirados %s" % [placed, no_damage, dying, jet, gone])

func _test_red_cosmetic_shot() -> void:
	var ng := NetGame.new()
	ng.name = "NetGameShotTest"
	ng.scene = main
	main.add_child(ng)
	ng._dummy_shooter = StaticBody3D.new()
	ng.add_child(ng._dummy_shooter)
	var before: int = Projectile.live_count(false)
	ng.client_apply_shot([0, Vector3(0.0, 5.0, 60.0), Vector3.FORWARD, 200.0, false, 0.35, 4.0, Color.RED, 1.0, 0.0, "", 0.0, true, 0, 0.0])
	var after: int = Projectile.live_count(false)
	var p: Projectile = Projectile._live_player.back() if not Projectile._live_player.is_empty() else null
	var cosmetic: bool = p != null and is_equal_approx(p.damage, 0.0) and p.heavy and p.collision_mask == CollisionLayers.PLAYER_PROJECTILE_MASK
	ng.queue_free()
	await _frames(2)
	_check("Red: los disparos que llegan del anfitrión se ven igual pero no hacen daño (el daño ya lo resolvió el anfitrión)",
		after == before + 1 and cosmetic, "vivos %d → %d · sin daño %s" % [before, after, cosmetic])

func _test_red_online_no_pause() -> void:
	var pm := main.find_child("PauseMenu", true, false) as PauseMenu
	var prev: int = NetSession.role
	NetSession.role = NetSession.Role.HOST
	pm.open()
	var running: bool = not get_tree().paused
	pm.close()
	var ts: float = Engine.time_scale
	_gfm().hit_stop(0.2)
	var no_stop: bool = is_equal_approx(Engine.time_scale, ts)
	NetSession.role = prev as NetSession.Role
	pm.open()
	var paused_offline: bool = get_tree().paused
	pm.close()
	var src: String = FileAccess.get_file_as_string("res://autoloads/NetSession.gd")
	var web_safe: bool = not src.contains("ENetMultiplayerPeer.new") and NetSession.available()
	_check("Red: en línea la pausa y el hit-stop no congelan a los demás (sin red sí pausa) y el código compila en la build web",
		running and no_stop and paused_offline and web_safe,
		"juego sigue %s · sin hit-stop %s · pausa local %s · web %s" % [running, no_stop, paused_offline, web_safe])

func _test_red_room_code() -> void:
	var clean: bool = RoomLink.clean_code("482 913") == "482913" and RoomLink.clean_code("48-29-13x") == "482913" \
		and RoomLink.clean_code("12") == "12" and RoomLink.pretty_code("482913") == "482 913"
	NetSession.join_room("48 29")
	var short_rejected: bool = NetSession.room == null and not NetSession.is_online() and NetSession.status.contains("6 cifras")
	var old: Dictionary = {"id": "aaa", "date": "2026-12-24 10:00:00"}
	var newer: bool = NetSession.is_newer({"id": "bbb", "date": "2026-12-25 10:00:00"}, old) \
		and not NetSession.is_newer({"id": "aaa", "date": "2026-12-25 10:00:00"}, old) \
		and not NetSession.is_newer({"id": "bbb", "date": "2026-12-20 10:00:00"}, old) and not NetSession.is_newer({}, old)
	NetSession._set_status("Sin conexión")
	_check("Red: el código de sala acepta espacios y guiones, uno incompleto no conecta y solo se avisa de una versión más nueva",
		clean and short_rejected and newer and RoomLink.supported(),
		"limpio %s · corto rechazado %s · versión %s · WebRTC %s" % [clean, short_rejected, newer, RoomLink.supported()])

func _test_red_online_page() -> void:
	var pm := main.find_child("PauseMenu", true, false) as PauseMenu
	var hs: HangarScreen = pm.hud.hangar_screen
	hs.open(pm.hud._chassis_list, gv3.chassis, true, true)
	hs.online_pressed.emit()
	var opened: bool = pm.visible and (pm._pages["net"] as Control).visible and hs.covered
	for k: String in ["4", "8", "2", "9", "1"]:
		pm._on_key(k)
	var waits: bool = pm.net_room_join_btn.disabled
	pm._on_key("3")
	var ready: bool = not pm.net_room_join_btn.disabled and pm.net_code_edit.text == "482 913"
	pm._on_key("Borrar")
	var erased: bool = pm.net_code_edit.text == "48291"
	pm.net_code_edit.text = ""
	pm.close()
	var back: bool = hs.is_open() and not hs.covered and get_tree().paused
	hs.close(true)
	var resumed: bool = not get_tree().paused
	_check("Red: «Jugar en línea» se abre desde el hangar, el teclado en pantalla escribe el código y al volver el hangar sigue en pausa",
		opened and waits and ready and erased and back and resumed,
		"abre %s · espera 6 cifras %s · listo %s · borra %s · vuelve %s · reanuda %s" % [opened, waits, ready, erased, back, resumed])

# =====================================================================
# E1: estabilidad y 60 Hz
# =====================================================================
func _feed_s(g: PerfGovernor, ms: float, secs: float) -> void:
	for i: int in int(secs * 1000.0 / ms):
		g.feed(ms)

func _test_e1_governor() -> void:
	var g := PerfGovernor.new()
	_feed_s(g, 16.7, 60.0)
	var steady: bool = g.step == 0
	_feed_s(g, 25.0, 2.6)
	var down: int = g.step
	g.feed(4000.0)            # carga o pestaña oculta: no cuenta
	var ignores_spike: bool = g.step == down
	_feed_s(g, 30.0, 60.0)
	var floor_ok: bool = g.step == PerfGovernor.STEPS.size() - 1
	_feed_s(g, 16.7, 12.0)
	var up: bool = g.step == PerfGovernor.STEPS.size() - 2
	# Subir empeoró: baja y la próxima subida tarda más (sin vaivén).
	_feed_s(g, 25.0, 2.1)
	var back: int = g.step
	_feed_s(g, 16.7, 12.0)
	var waits: bool = g.step == back
	_feed_s(g, 16.7, 12.0)
	var retries: bool = g.step == back - 1
	_check("60 Hz: el gobernador baja con cuadros lentos, ignora cargas, respeta el mínimo y sube con espera creciente",
		steady and down == 1 and ignores_spike and floor_ok and up and back == PerfGovernor.STEPS.size() - 1 and waits and retries,
		"estable %s · baja %d · carga %s · mínimo %s · sube %s · espera %s · reintenta %s" % [steady, down, ignores_spike, floor_ok, up, waits, retries])

func _test_e1_trim() -> void:
	var ok: bool = true
	for q: Dictionary in Settings.PROFILES:
		var prev: Dictionary = q.duplicate(true)
		for lvl: int in [1, 2, 3]:
			var t: Dictionary = PerfGovernor.trim(q.duplicate(true), lvl)
			ok = ok and t.particles < prev.particles and t.decor < prev.decor and t.dist <= prev.dist and t.fx_cap <= prev.fx_cap
			# Lo que cambia variantes de shader no se toca en caliente.
			for k: String in ["shadows", "splits", "filter", "glow", "ssao", "height_fog", "msaa", "ssr"]:
				ok = ok and t[k] == q[k]
			prev = t
	_check("60 Hz: cada nivel recorta más y nunca cambia opciones que recompilan shaders", ok, "")

## Otras pruebas liberan zombis del director (el juego nunca lo hace): fuera de sus listas.
func _drop_freed(d: WaveDirector) -> void:
	d._alive.assign(d._alive.filter(func(z: Variant) -> bool: return is_instance_valid(z)))
	for id: Variant in d._pools:
		d._pools[id] = (d._pools[id] as Array).filter(func(z: Variant) -> bool: return is_instance_valid(z))

func _test_e1_run_save() -> void:
	await _reset_gv3()
	var d := main.get_node("WaveDirector") as WaveDirector
	_drop_freed(d)
	var up := gv3.get_node("Upgrades") as UpgradeManager
	var build := gv3.get_node("Build") as BuildManager
	var path: String = "user://test_run.json"
	var old_levels: Dictionary = up.levels.duplicate()
	var old: Array = [d.wave, d.score, d.kills]
	_clear_build(build)
	var u: UpgradeData = up.catalog[0]
	up.set_levels({u.id: 1})
	build.equip(BuildManager.catalog()[0])
	d.wave = 6
	d.score = 1234
	d.kills = 77
	var saved: bool = RunSave.save(RunSave.capture(d, gv3), path)
	var run: Dictionary = RunSave.read(path)
	up.set_levels({})
	_clear_build(build)
	d.wave = 0
	RunSave.restore(run, d, gv3)
	var back: bool = d.wave == 6 and d.score == 1234 and d.kills == 77 and up.level_of(u.id) == 1 \
		and build.to_ids() == [BuildManager.catalog()[0].id] and RunSave.chassis_of(run) == gv3.chassis
	d._begin_wave()
	var next: bool = d.wave == 7
	d.phase = WaveDirector.Phase.IDLE
	# Archivo dañado o de otra versión: se ignora sin error.
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{roto")
	f.close()
	var bad: bool = RunSave.read(path).is_empty() and RunSave.read("user://no_existe.json").is_empty()
	DirAccess.remove_absolute(path)
	# El hangar inicial ofrece continuar; entre oleadas no.
	var hs := _hs()
	var hud := main.get_node("HUD") as HUD
	hs.open(hud._chassis_list, gv3.chassis, false, false)
	hs.offer_run(run)
	var offered: bool = hs._continue_btn.visible and hs._continue_btn.text.contains("7")
	hs.offer_run({})
	var hidden: bool = not hs._continue_btn.visible
	hs.close(true)
	_clear_build(build)
	up.set_levels(old_levels)
	d.wave = old[0]
	d.score = old[1]
	d.kills = old[2]
	d.phase = WaveDirector.Phase.IDLE
	_park_enemies()
	_check("Estabilidad: la partida se guarda por oleada, se recupera entera y un archivo dañado no rompe nada",
		saved and back and next and bad and offered and hidden,
		"guardada %s · recuperada %s · sigue en la 7 %s · dañado %s · botón %s/%s" % [saved, back, next, bad, offered, hidden])

func _test_e1_single_death() -> void:
	await _reset_gv3()
	# Dos blindados casi muertos y casi rotos: la ruptura de uno rompe al otro, cuya
	# explosión remata al primero mientras aún procesa su propio golpe.
	var a: Zombie = await _spawn_zombie("brute", Vector3(60.0, 0.0, 60.0))
	var b: Zombie = await _spawn_zombie("brute", Vector3(64.0, 0.0, 60.0))
	await _frames(3)
	var deaths: Dictionary = {a: 0, b: 0}
	for z: Zombie in [a, b]:
		z.died.connect(func(who: Zombie) -> void: deaths[who] += 1)
		z.plates = 0.0
		z.health = 10.0
		z._break = z.data.break_gauge - 1.0
	a.take_damage(50.0, a.get_aim_point(), Vector3.ZERO, true, gv3.global_position, 2.0, 50.0)
	var counts: Array = [deaths[a], deaths[b]]
	a.queue_free()
	b.queue_free()
	await _frames(2)
	_check("Estabilidad: dos rupturas encadenadas cuentan una sola muerte por zombi", counts == [1, 1], "muertes %s" % [counts])

func _test_e1_prewarm() -> void:
	var d := main.get_node("WaveDirector") as WaveDirector
	_drop_freed(d)
	d.prewarm()
	d.prewarm()   # repetir no duplica
	var twice: int = d.find_children("HordeWarmup*", "", false, false).size()
	for i: int in 200:
		await get_tree().process_frame
		if d.get_node_or_null("HordeWarmup") == null:
			break
	var sizes: Dictionary = {}
	var quiet: bool = true
	for id: StringName in HordeWarmup.COUNT:
		sizes[id] = (d._pools[id] as Array).size()
		for z: Zombie in d._pools[id]:
			quiet = quiet and z.is_free() and not z.visible and not z.is_in_group(&"enemies")
	var enough: bool = true
	for id: StringName in HordeWarmup.COUNT:
		enough = enough and sizes[id] >= HordeWarmup.COUNT[id]
	# Con el pool lleno, aparecer no crea nada.
	var before: int = d.get_child_count()
	var z: Zombie = d._take_from_pool(&"runner")
	var reused: bool = d.get_child_count() == before and z.is_free()
	_check("60 Hz: la horda se construye por adelantado, oculta e inactiva, y aparecer no crea zombis nuevos",
		twice == 1 and enough and quiet and reused, "%s · inactivos %s · reutiliza %s" % [sizes, quiet, reused])

func _test_e1_far_anim() -> void:
	await _reset_gv3()
	var z: Zombie = await _spawn_zombie("runner", gv3.global_position + Vector3(20.0, 0.0, 0.0))
	z._target = gv3
	var near: int = z._anim_interval()
	z.global_position = gv3.global_position + Vector3(80.0, 0.0, 0.0)
	var mid: int = z._anim_interval()
	z.global_position = gv3.global_position + Vector3(130.0, 0.0, 0.0)
	var far: int = z._anim_interval()
	z.queue_free()
	await _frames(2)
	_check("60 Hz: los zombis lejanos animan 1 de cada 2 o 4 ticks; los cercanos, siempre", [near, mid, far] == [1, 2, 4], "%d/%d/%d" % [near, mid, far])

# =====================================================================
# E2: siluetas propias e impactos
# =====================================================================
func _test_e2_silhouettes() -> void:
	# Proporciones por pieza: ningún par de chasis comparte la forma de pierna y torso.
	var seen: Dictionary = {}
	var dup: Array = []
	var bad: Array = []
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]:
		var data := _chassis(id)
		var b := ChassisBuilder.new()
		b._data = data
		var key: String = str([b._sculpt_for("Shin"), b._sculpt_for("Chest")])
		if seen.has(key):
			dup.append([id, seen[key]])
		seen[key] = id
		var v: Node3D = ChassisBuilder.build_visual(data)
		for n: Node in v.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh == null or mi.mesh.get_surface_count() == 0 or not mi.mesh.get_aabb().size.is_finite():
				bad.append([id, mi.name])
		v.free()
	_check("Gráficos: cada mecha tiene su propia silueta de pierna y torso, con mallas válidas", dup.is_empty() and bad.is_empty(), "repetidas %s · inválidas %s" % [dup, bad])

func _test_e2_flash_pool() -> void:
	for i: int in FX.MAX_FLASHES * 3:
		FX.hit_flash(Vector3(float(i), 5.0, 0.0), 4.0, Color.ORANGE)
	var n: int = FX._flashes.size()
	var shown: bool = FX._flashes[0].visible
	await _seconds(0.6)
	var off: bool = true
	for f: MeshInstance3D in FX._flashes:
		off = off and not f.visible
	_check("Gráficos: los destellos de impacto reutilizan un pool fijo y se apagan solos", n == FX.MAX_FLASHES and shown and off, "%d nodos · visible %s · apagados %s" % [n, shown, off])

# =====================================================================
# E3: jefe con partes rompibles y escuadra aliada
# =====================================================================
func _spawn_boss_test(pos: Vector3) -> BossZombie:
	var b := Zombie.create(load("res://data/zombies/boss.tres") as ZombieData) as BossZombie
	main.add_child(b)
	await _frames(2)
	b.activate(pos)
	await _frames(2)
	return b

func _test_e3_boss_parts() -> void:
	await _reset_gv3()
	var b: BossZombie = await _spawn_boss_test(gv3.global_position + Vector3(0.0, 0.0, -70.0))
	b.set_physics_process(false)   # quieto: se mide el daño, no la pelea
	var full: bool = b.parts_left() == 4
	var r0: float = b.smash_radius()
	var hp0: float = b.health
	# Las armas llegan a cada parte: proyectil real contra la maza.
	var mace: BossPart = b.parts[&"mace"]
	await _frames(2)
	var q := PhysicsRayQueryParameters3D.create(mace.global_position + Vector3(18.0, 6.0, 0.0), mace.global_position, CollisionLayers.PLAYER_PROJECTILE_MASK, [gv3.get_rid()])
	var hit: Dictionary = b.get_world_3d().direct_space_state.intersect_ray(q)
	var reachable: bool = not hit.is_empty() and hit.collider == mace
	mace.take_damage(200.0, mace.global_position, Vector3.ZERO, true, gv3.global_position)
	var bleeds: bool = mace.health < mace.max_health and b.health < hp0 and hp0 - b.health < 200.0
	mace.take_damage(5000.0, mace.global_position, Vector3.ZERO, true, gv3.global_position)
	var off: bool = not mace.is_targetable() and not mace.is_in_group(&"enemies") and not (b._pivots[&"Elbow_R"] as Node3D).visible
	var weaker: bool = b.smash_radius() < r0 * 0.6 and b.parts_left() == 3
	# Sin casco el cuerpo recibe más daño.
	var h1: float = b.health
	b.take_damage(100.0, b.get_aim_point(), Vector3.ZERO, false, gv3.global_position)
	var d1: float = h1 - b.health
	b.parts[&"helm"].take_damage(5000.0, b.global_position, Vector3.ZERO, false, gv3.global_position)
	b._broken_t = 0.0
	var h2: float = b.health
	b.take_damage(100.0, b.get_aim_point(), Vector3.ZERO, false, gv3.global_position)
	var d2: float = h2 - b.health
	# Reutilizado del pool vuelve entero.
	b.deactivate()
	b.activate(gv3.global_position + Vector3(0.0, 0.0, -70.0))
	var again: bool = b.parts_left() == 4 and (b._pivots[&"Elbow_R"] as Node3D).visible and mace.is_targetable()
	b.queue_free()
	await _frames(2)
	_check("Jefe: cada parte se apunta y rompe por separado, desangra al cuerpo, quita su ataque y el pool la repone",
		full and reachable and bleeds and off and weaker and d2 > d1 * 1.4 and again,
		"4 partes %s · alcanzable %s · desangra %s · rota %s · golpe menor %s · cuerpo %.0f → %.0f · repuesta %s" % [full, reachable, bleeds, off, weaker, d1, d2, again])

func _test_e3_boss_attacks() -> void:
	await _reset_gv3()
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	var b: BossZombie = await _spawn_boss_test(gv3.global_position + Vector3(0.0, 0.0, -30.0))
	b._target = gv3
	var res: Dictionary = {}
	# Pisotón: avisa, y luego daña dentro del radio.
	b.global_position = gv3.global_position + Vector3(0.0, 0.0, -14.0)
	b._begin(&"smash")
	await _frames(20)
	res.aviso = b._ring.visible and gv3.health >= 99999.0
	await _seconds(1.2)
	res.pisoton = gv3.health < 99999.0
	# Lluvia de ácido: proyectiles enemigos.
	Projectile.clear_all()
	b._begin(&"barrage")
	await _seconds(1.1)
	res.acido = Projectile.live_count(true) >= 5
	# Embestida: avanza rápido en línea.
	b.global_position = gv3.global_position + Vector3(0.0, 0.0, -45.0)
	var z0: float = b.global_position.z
	b._begin(&"charge")
	await _seconds(1.9)
	res.embestida = b.global_position.z - z0 > 18.0
	# Salto: cae donde estaba el jugador y no queda bajo el suelo.
	b._stop_attack()
	b._set_state(Zombie.Z.CHASE)
	b.global_position = gv3.global_position + Vector3(0.0, 0.0, -60.0)
	b._begin(&"leap")
	await _seconds(2.4)
	res.salto = Vector2(b.global_position.x - gv3.global_position.x, b.global_position.z - gv3.global_position.z).length() < 25.0 and b.global_position.y > -2.0
	res.mascara = b.collision_mask == CollisionLayers.ENEMY_BODY_MASK
	b.queue_free()
	Projectile.clear_all()
	await _frames(2)
	_check("Jefe: pisotón con aviso, lluvia de ácido, embestida y salto que cae junto al jugador", not res.values().has(false), str(res))

func _test_e3_boss_wave() -> void:
	await _reset_gv3()
	var d := main.get_node("WaveDirector") as WaveDirector
	_drop_freed(d)
	for z: Zombie in d._alive.duplicate():
		z.deactivate()
	d._alive.clear()
	d.wave = 4
	d._begin_wave()
	var bosses: Array = d._alive.filter(func(z: Zombie) -> bool: return z is BossZombie)
	var one: bool = bosses.size() == 1 and d.wave == 5
	var bar := (main.get_node("HUD") as HUD).find_child("BossBar", true, false) as BossBar
	await _frames(3)
	await get_tree().process_frame
	var shown: bool = bar.visible and bar.boss == bosses[0]
	var b: BossZombie = bosses[0]
	var n0: int = d._alive.size()
	d._on_boss_roar(b)
	var helped: bool = d._alive.size() == mini(n0 + 5, d.hard_alive_cap)
	b.health = 1.0
	b.take_damage(500.0, b.get_aim_point(), Vector3.ZERO, false, gv3.global_position)
	var dead: bool = not b.active and not d._alive.has(b) and b.parts_left() == 0
	await _seconds(1.4)
	var hidden: bool = not bar.visible and b.is_free()
	var none: bool = not d.is_boss_wave(4) and not d.is_boss_wave(6) and d.is_boss_wave(10)
	for z: Zombie in d._alive.duplicate():
		z.deactivate()
	d._alive.clear()
	d.wave = 0
	d.phase = WaveDirector.Phase.IDLE
	_check("Jefe: aparece uno en la oleada 5 (y cada 5), con barra propia, refuerzos al rugir, y al morir limpia todo",
		one and shown and helped and dead and hidden and none,
		"uno %s · barra %s · refuerzos %s · muere %s · limpia %s · solo múltiplos %s" % [one, shown, helped, dead, hidden, none])

func _make_test_squad() -> SquadController:
	var sq := SquadController.new()
	sq.leader = gv3
	main.add_child(sq)
	await sq.set_count(2)
	await _frames(5)
	return sq

func _test_e3_squad_fights() -> void:
	await _reset_gv3()
	gv3.apply_chassis(_chassis("sr5"))   # el jugador usa el SR-5: entra el siguiente de la lista
	var sq: SquadController = await _make_test_squad()
	var ids: Array = [sq.allies[0].chassis.id, sq.allies[1].chassis.id]
	var unique: bool = ids == [&"kage_pyro", &"m9_valkyr"]
	var groups_ok: bool = get_tree().get_nodes_in_group(&"player").size() == 1 and get_tree().get_nodes_in_group(&"allies").size() == 2
	# Vienen al combate y matan sin que el jugador haga nada.
	var foes: Array[Zombie] = []
	for i: int in 4:
		var z: Zombie = await _spawn_zombie("runner", gv3.global_position + Vector3(-18.0 + 12.0 * i, 0.0, -30.0))
		foes.append(z)
	var by_ally: Array = []
	for z: Zombie in foes:
		z.died.connect(func(w: Zombie) -> void: by_ally.append(w.killed_by_ally))
	for i: int in 24:
		await _seconds(0.5)
		if by_ally.size() == 4:
			break
	var kills: bool = by_ally.size() == 4 and not by_ally.has(false)
	# Muere y reaparece cerca del jugador.
	var a: MechaController = sq.allies[0]
	a.respawn_delay = 0.4
	a.take_damage(99999.0, a.global_position)
	var died: bool = not a.alive
	await _seconds(1.0)
	var back: bool = a.alive and a.global_position.distance_to(gv3.global_position) < 40.0
	await sq.set_count(0)
	await _frames(3)
	var gone: bool = get_tree().get_nodes_in_group(&"allies").is_empty()
	sq.queue_free()
	for z: Zombie in foes:
		z.queue_free()
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("Escuadra: dos aliados con chasis distintos al tuyo pelean solos, reaparecen a tu lado y se pueden retirar",
		unique and groups_ok and kills and died and back and gone,
		"chasis %s · grupos %s · bajas de aliados %s · muere %s · vuelve %s · retirados %s" % [ids, groups_ok, by_ally, died, back, gone])

func _test_e3_squad_quiet() -> void:
	await _reset_gv3()
	var sq: SquadController = await _make_test_squad()
	var gfm := _gfm()
	var seen: Dictionary = {"impactos": 0, "jugador": 0, "sacudidas": 0}
	var c1 := func(_p: Vector3, _d: float, _h: bool, _t: bool) -> void: seen.impactos += 1
	var c2 := func(_d: float, _s: Vector3) -> void: seen.jugador += 1
	var c3 := func(_a: float, _o: Vector3, _f: bool) -> void: seen.sacudidas += 1
	gfm.impact_registered.connect(c1)
	gfm.player_damaged.connect(c2)
	gfm.trauma_requested.connect(c3)
	var z: Zombie = await _spawn_zombie("brute", gv3.global_position + Vector3(40.0, 0.0, -20.0))
	z.set_physics_process(false)
	z.plates = 0.0
	# Disparo de aliado contra disparo del jugador: mismo daño de origen.
	var h0: float = z.health
	Projectile.fire(sq.allies[1], z.get_aim_point() + Vector3(0.0, 0.0, 8.0), Vector3.FORWARD, 200.0, {"damage": 100.0, "heavy": true})
	await _frames(8)
	var ally_dmg: float = h0 - z.health
	var quiet: bool = seen.impactos == 0 and seen.sacudidas == 0
	sq.allies[0].take_damage(10.0, sq.allies[0].global_position)
	quiet = quiet and seen.jugador == 0
	h0 = z.health
	Projectile.fire(gv3, z.get_aim_point() + Vector3(0.0, 0.0, 8.0), Vector3.FORWARD, 200.0, {"damage": 100.0, "heavy": true})
	await _frames(8)
	var my_dmg: float = h0 - z.health
	var loud: bool = seen.impactos > 0
	gfm.impact_registered.disconnect(c1)
	gfm.player_damaged.disconnect(c2)
	gfm.trauma_requested.disconnect(c3)
	z.queue_free()
	sq.queue_free()
	for a: MechaController in sq.allies:
		a.queue_free()
	await _frames(3)
	var clean: bool = not gfm.ally_ctx
	_check("Escuadra: los golpes de aliados no sacuden ni marcan al jugador y pegan menos; los tuyos siguen igual",
		quiet and loud and clean and ally_dmg > 0.0 and is_equal_approx(ally_dmg, my_dmg * gfm.ALLY_DAMAGE),
		"callados %s · míos %s · daño %.0f / %.0f · contexto limpio %s · %s" % [quiet, loud, ally_dmg, my_dmg, clean, seen])

# =====================================================================
# E4 · MECHA REAL: brazos, cadera, pies, transiciones y táctil limpio
# =====================================================================
const E4_CHASSIS: Array[String] = ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]
const E4_SPOT := Vector3(-80.0, 0.0, 95.0)

## Flexión con signo del codo: positiva = el antebrazo va hacia delante.
func _e4_elbow(side: String) -> float:
	var up: Vector3 = -gv3.get_pivot(StringName("Shoulder_" + side)).global_basis.y.normalized()
	var fore: Vector3 = -gv3.get_pivot(StringName("Elbow_" + side)).global_basis.y.normalized()
	return rad_to_deg(up.signed_angle_to(fore, gv3.get_pivot(StringName("Shoulder_" + side)).global_basis.x.normalized()))

func _e4_forearm_error(side: String) -> float:
	var el: Node3D = gv3.get_pivot(StringName("Elbow_" + side))
	var sh: Node3D = gv3.get_pivot(StringName("Shoulder_" + side))
	return rad_to_deg((-el.global_basis.y.normalized()).angle_to((gv3.aim_target() - sh.global_position).normalized()))

func _e4_world_foot(i: int) -> Vector3:
	return gv3.get_pivot(&"Ankle_L" if i == 0 else &"Ankle_R").global_position

## En los 7: codos hacia delante siempre; al apuntar, antebrazos y cañón a la mira.
func _test_e4_arms_forward_and_aim() -> void:
	var bad: Array = []
	var worst_arm: float = 0.0
	var worst_cannon: float = 0.0
	for id: String in E4_CHASSIS:
		gv3.apply_chassis(_chassis(id))
		for st: String in ["quieto", "corre", "arriba", "abajo"]:
			await _reset_gv3(E4_SPOT)
			if st == "corre":
				Input.action_press("move_forward")
			for i: int in 45:
				if st == "arriba" or st == "abajo":
					gv3.aim_hold_time = 0.5
					gv3.camera_rig.pitch = 0.4 if st == "arriba" else -0.2
				await _frames(1)
				if i > 10:
					for s: String in ["L", "R"]:
						if _e4_elbow(s) < 2.0:
							bad.append([id, st, s, snappedf(_e4_elbow(s), 0.1)])
			if st == "arriba" or st == "abajo":
				worst_arm = maxf(worst_arm, maxf(_e4_forearm_error("L"), _e4_forearm_error("R")))
				var yoke := gv3.visual.find_child("ArtilleryYoke", true, false) as Node3D
				if yoke != null:
					var dir: Vector3 = (gv3.aim_target() - yoke.global_position).normalized()
					worst_cannon = maxf(worst_cannon, rad_to_deg((-yoke.global_basis.z.normalized()).angle_to(dir)))
			_release_all()
	gv3.apply_chassis(_chassis("gv3"))
	_check("Mecha real: en los 7 los codos doblan hacia delante y, al apuntar, brazos y cañón de hombro van a la mira",
		bad.is_empty() and worst_arm < 5.0 and worst_cannon < 5.0,
		"codos atrás %s · peor brazo %.1f° · peor cañón %.1f°" % [bad.slice(0, 4), worst_arm, worst_cannon])

## Andar de lado o hacia atrás apuntando: torso a la mira, piernas al avance, con límite.
func _test_e4_hips_follow_travel() -> void:
	var out: Array[String] = []
	var ok: bool = true
	for c: Array in [["move_right", -90.0], ["move_left", 90.0], ["move_back", 0.0], ["move_forward", 0.0]]:
		await _reset_gv3(E4_SPOT)
		Input.action_press(c[0])
		for i: int in 50:
			gv3.aim_hold_time = 0.5
			await _frames(1)
		var hip: float = rad_to_deg(gv3.pose().hip_yaw)
		var chest: Vector3 = -gv3.get_pivot(&"Spine").global_basis.z
		var err: float = rad_to_deg(Vector2(chest.x, chest.z).angle_to(Vector2(0.0, -1.0)))
		ok = ok and absf(hip - float(c[1])) < 14.0 and absf(err) < 14.0 and absf(hip) <= rad_to_deg(MechaPose.HIP_LIMIT) + 0.1
		out.append("%s cadera %.0f° torso %.0f°" % [c[0], hip, err])
		_release_all()
	_check("Mecha real: apuntando de lado la cadera sigue el avance y el torso la mira (con límite); hacia atrás no gira 180°",
		ok, " · ".join(out))

## El pie apoyado se queda quieto en el suelo aunque el cuerpo avance.
## Mide la marcha: E6 cambia los pasos por deslizamiento a los 0,6 s, así que aquí se apaga.
func _test_e4_feet_planted() -> void:
	await _reset_gv3(E4_SPOT)
	gv3.skate_enabled = false
	Input.action_press("move_forward")
	await _frames(40)
	var slip: float = 0.0
	var n: int = 0
	var travel: float = 0.0
	var steps: int = 0
	var prev: Array[Vector3] = [_e4_world_foot(0), _e4_world_foot(1)]
	var was: Array[bool] = [gv3.pose().planted[0], gv3.pose().planted[1]]
	var max_y: float = -INF
	var min_y: float = INF
	var body: Vector3 = gv3.global_position
	for i: int in 60:
		await _frames(1)
		travel += gv3.global_position.distance_to(body)
		body = gv3.global_position
		for f: int in 2:
			var p: Vector3 = _e4_world_foot(f)
			var pl: bool = gv3.pose().planted[f]
			if pl and was[f]:
				slip += Vector2(p.x - prev[f].x, p.z - prev[f].z).length()
				n += 1
			if pl and not was[f]:
				steps += 1
			max_y = maxf(max_y, p.y)
			min_y = minf(min_y, p.y)
			prev[f] = p
			was[f] = pl
	_release_all()
	gv3.skate_enabled = true
	var ratio: float = (slip / maxf(n, 1)) / maxf(travel / 60.0, 0.001)
	_check("Mecha real: el pie apoyado se clava (resbala menos del 30 % de lo que avanza el cuerpo) y el otro se levanta",
		ratio < 0.3 and steps >= 2 and max_y - min_y > gv3.chassis.height * 0.03,
		"resbalón %.0f %% · pasos %d · levanta %.2f m" % [ratio * 100.0, steps, max_y - min_y])

## Cambios bruscos (andar → apuntar → frenar → saltar → caer): ninguna pieza da tirones.
func _test_e4_pose_continuity() -> void:
	await _reset_gv3(E4_SPOT)
	var names: Array[StringName] = [&"Pelvis", &"Spine", &"Neck", &"Hip_L", &"Knee_L", &"Hip_R", &"Knee_R", &"Shoulder_L", &"Elbow_L", &"Shoulder_R", &"Elbow_R"]
	var last: Dictionary = {}
	for nm: StringName in names:
		last[nm] = gv3.get_pivot(nm).quaternion
	var worst: float = 0.0
	var who: StringName = &""
	var dip: float = 0.0
	var rest: float = gv3.get_pivot(&"Pelvis").position.y
	for i: int in 190:
		match i:
			0: Input.action_press("move_forward")
			45: Input.action_press("move_right")
			80:
				Input.action_release("move_forward")
				Input.action_release("move_right")
			105: gv3.velocity.y = 14.0
		if i > 30 and i < 70:
			gv3.aim_hold_time = 0.3
		await _frames(1)
		for nm: StringName in names:
			var q: Quaternion = gv3.get_pivot(nm).quaternion
			var d: float = rad_to_deg(q.angle_to(last[nm]))
			if d > worst:
				worst = d
				who = nm
			last[nm] = q
		if i > 110:
			dip = maxf(dip, rest - gv3.get_pivot(&"Pelvis").position.y)
	_release_all()
	await _frames(60)
	var settled: bool = absf(gv3.get_pivot(&"Pelvis").position.y - rest) < 0.06
	_check("Mecha real: andar, apuntar, frenar, saltar y caer sin tirones de pose; al aterrizar se comprime y se recupera",
		worst < 28.0 and dip > 0.1 and settled, "peor giro en 1 tick %.1f° (%s) · hundimiento %.2f · asienta %s" % [worst, who, dip, settled])

## HANGAR en el riel de arriba; FORMA y BLANCO junto al arco, de al menos 9 mm en un celular de
## 68 mm de alto, y no más lejos del ATAQUE que la DEFINITIVA. El abanico de formas cabe en pantalla.
func _test_e4_touch_rail() -> void:
	await _reset_gv3()
	var tc := _moba_on()
	gv3.apply_chassis(_chassis("m9_valkyr"))
	await _reset_gv3()
	var bad: Array = []
	for s: Vector2 in [Vector2(2340, 1080), Vector2(2400, 1080), Vector2(1920, 1440), Vector2(1920, 1080)] as Array[Vector2]:
		tc.layout_for(s)
		for b: Dictionary in tc._buttons:
			var rail: bool = b.id in [&"hangar", &"pause", &"view"]
			if rail and (b.pos as Vector2).y > s.y * 0.15:
				bad.append([s, b.id, "no está arriba"])
			if not rail and (b.pos as Vector2).x < s.x * 0.5 and b.id != &"descend":
				bad.append([s, b.id, "fuera del pulgar derecho"])
			if b.id in [&"transform", &"lock"]:
				var at: Dictionary = Settings.touch_layout.resolve(s)
				var fire: Vector2 = at[&"fire"].pos
				if float(b.r) * 2.0 / s.y * 68.0 < 8.9:
					bad.append([s, b.id, "chico"])
				if fire.distance_to(b.pos) > fire.distance_to(at[&"special"].pos) * 1.1:
					bad.append([s, b.id, "lejos del pulgar"])
	tc._layout()
	var view: Vector2 = get_viewport().get_visible_rect().size
	var opts: Array[Dictionary] = tc.form_radial_positions()
	for i: int in opts.size():
		var p: Vector2 = opts[i].pos
		var r: float = opts[i].r
		if not Rect2(Vector2.ZERO, view).grow(-r).has_point(p):
			bad.append(["radial fuera", p])
		for j: int in range(i + 1, opts.size()):
			if p.distance_to(opts[j].pos) < r + float(opts[j].r):
				bad.append(["radial solapado", i, j])
		if p.distance_to(_btn_pos(tc, &"fire")) < r + 130.0:
			bad.append(["radial sobre disparo", i])
		for id: StringName in [&"salvo", &"special", &"cannon"]:
			if p.distance_to(_btn_pos(tc, id)) < r + 40.0:
				bad.append(["radial sobre", id, i])
	_moba_off()
	gv3.apply_chassis(_chassis("gv3"))
	_check("Táctil: HANGAR en riel superior; FORMA y BLANCO de 9 mm junto al arco del pulgar; el selector de formas no se solapa",
		bad.is_empty() and opts.size() >= 2, "problemas %s · formas %d" % [bad, opts.size()])

## El Clásico guardado antes de E4 pasa una vez al diseño limpio; elegirlo después se respeta.
func _test_e4_layout_migration() -> void:
	var path := "user://test_e4_controles.cfg"
	var cf := ConfigFile.new()
	cf.set_value("layout", "preset", int(TouchLayout.Preset.CLASSIC))
	cf.set_value("camera", "sens_x", 1.7)
	cf.save(path)
	var a := TouchLayout.new()
	var moved: bool = a.load_from(path) and a.preset == TouchLayout.Preset.MOBA and is_equal_approx(a.look_sens_x, 1.7)
	a.apply_preset(TouchLayout.Preset.CLASSIC)
	a.save(path)
	var b := TouchLayout.new()
	var kept: bool = b.load_from(path) and b.preset == TouchLayout.Preset.CLASSIC
	_check("Táctil: un Clásico antiguo pasa una sola vez al diseño limpio (sensibilidad intacta) y volver a elegirlo se respeta",
		moved and kept, "migra %s · respeta %s" % [moved, kept])

## En el celular no aparece ninguna tecla de PC.
func _test_e4_touch_hud_no_keys() -> void:
	await _reset_gv3()
	_moba_on()
	var hud := main.get_node("HUD") as HUD
	hud.set_touch_layout(true)
	await _frames(4)
	var keys: Array[String] = []
	var rx := RegEx.create_from_string("(\\bCLIC\\b|\\bclic\\b|H hangar|CON X\\b|^V ·|^[A-Z]$)")
	for l: Node in hud.find_children("*", "Label", true, false):
		var lb := l as Label
		if lb.is_visible_in_tree() and rx.search(lb.text) != null:
			keys.append(lb.text)
	hud.set_touch_layout(false)
	var pc_ok: bool = hud._fire_key.visible and hud._cannon_bar.visible
	_moba_off()
	_check("Táctil: el HUD no muestra teclas de PC; al volver a teclado reaparecen", keys.is_empty() and pc_ok,
		"teclas %s · PC %s" % [keys, pc_ok])


# =====================================================================
# E5 · GV-3 de Blender, daño por zonas, reacción, partículas y estilo cómic
# =====================================================================
func _test_e5_gv3_model() -> void:
	var v: Node3D = ChassisBuilder.build_visual(_chassis("gv3"))
	var slots: PackedStringArray = v.get_meta(&"glb_slots", PackedStringArray())
	var plates: int = v.find_children("Plate_*", "MeshInstance3D", true, false).size()
	var tris: int = 0
	for n: Node in v.get_node("RobotForm").find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (n as MeshInstance3D).mesh
		for i: int in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(i)
			tris += ((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arr[Mesh.ARRAY_INDEX] != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	var dc: int = MeshMerge.surface_count(v.get_node("RobotForm"))
	var gun := v.find_child("Rifle", true, false) as MeshInstance3D
	var gun_ok: bool = gun != null and gun.mesh is ArrayMesh and v.find_child("Muzzle_Primary", true, false) != null
	v.free()
	_check("E5 GV-3 de Blender: 14 piezas, 11 placas desprendibles, armas modeladas y presupuesto (≤ 40 superficies, ≤ 24 k triángulos)",
		slots.size() >= 14 and plates == 11 and gun_ok and dc <= 40 and tris <= 24000,
		"piezas %d · placas %d · superficies %d · triángulos %d" % [slots.size(), plates, dc, tris])

# E7 · GV-3: un solo modelo para robot, caza y guardián
func _model_bounds(root: Node, rel: Node, skip: PackedStringArray) -> AABB:
	var out := AABB()
	var first: bool = true
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var by_model: bool = false
		var q: Node = mi
		while q != null and q != root:
			if skip.has(String(q.name)):
				by_model = false
				break
			by_model = by_model or String(q.name).begins_with("Model_")
			q = q.get_parent()
		if not by_model:
			continue
		var xf: Transform3D = ModelLibrary.xform_to(mi, rel)
		for i: int in mi.mesh.get_surface_count():
			for pt: Vector3 in mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				out = AABB(xf * pt, Vector3.ZERO) if first else out.expand(xf * pt)
				first = false
	return out

func _test_e7_same_figure() -> void:
	var v: Node3D = ChassisBuilder.build_visual(_chassis("gv3"))
	var frame := v.find_child("Airframe", true, false) as Node3D
	var f := TransformFold.create(v, 8.0, frame.position.y)
	var rest_ok: bool = f.unified and (v.find_child("FoldRest", true, false) as Node3D).visible and not (v.find_child("DeployWing_L", true, false) as Node3D).visible
	# El robot plegado del todo y el modelo del caza ocupan el mismo sitio: el cambio no se nota.
	f.apply(1.0)
	var a: AABB = _model_bounds(v.get_node("RobotForm"), v, ["FoldRest"])
	var b: AABB = _model_bounds(v.get_node("JetForm"), v, [])
	var gap: float = maxf((a.position - b.position).length(), (a.end - b.end).length())
	var rifle := v.find_child("Rifle", true, false) as Node3D
	var jet_gun := v.find_child("JetWeaponMount_R", true, false).get_node("JetGun") as Node3D
	var gun_gap: float = ModelLibrary.xform_to(rifle, v).origin.distance_to(ModelLibrary.xform_to(jet_gun, v).origin)
	# Un caza que sabe qué zona es cada vértice: el daño se ve también volando.
	var zones := {}
	var veh := frame.get_node("Model_vehicle").find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var c1: PackedFloat32Array = veh.mesh.surface_get_arrays(0)[Mesh.ARRAY_CUSTOM1]
	for i: int in range(3, c1.size(), 4):
		zones[int(c1[i] / 10.0)] = true
	var mount := v.find_child("WeaponMount_R", true, false) as Node3D
	f.reset()
	var back_ok: bool = mount.position.distance_to(Vector3(0.6, -0.7425, -0.35)) < 0.01 and (v.find_child("FoldRest", true, false) as Node3D).visible
	v.free()
	_check("E7: robot plegado y caza son la misma figura (sin salto al cambiar), con armas y zonas de daño en su sitio",
		rest_ok and gap < 0.12 and gun_gap < 0.02 and zones.size() == 6 and not zones.has(0) and back_ok,
		"reposo %s · diferencia %.3f m · arma %.3f m · zonas %s · vuelve %s" % [rest_ok, gap, gun_gap, str(zones.keys()), back_ok])

func _test_e7_guardian_alive() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	await _tap(IN.GUARDIAN)
	await _seconds(gv3.transform_duration + gv3.fold_duration + 0.4)
	var fold: TransformFold = gv3._fold
	var hip := gv3.get_pivot(&"Hip_L")
	var still: Quaternion = hip.quaternion
	# El cañón del rifle mira hacia donde apunta la cámara (antebrazo = −Y).
	var el := gv3.get_pivot(&"Elbow_R")
	var want: Vector3 = (gv3.aim_target() - (gv3.global_position + Vector3.UP * 4.0)).normalized()
	var err: float = rad_to_deg((-el.global_basis.y).normalized().angle_to(want))
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(0.7)
	var sway: float = rad_to_deg(still.angle_to(hip.quaternion))
	var trail: float = fold.leg_sway.x
	Input.action_release(IN.MOVE_FORWARD)
	await _back_to_robot()
	_check("E7: guardián vivo: los brazos apuntan al blanco y las piernas arrastran la inercia al avanzar",
		err < 20.0 and sway > 5.0 and trail > 0.05,
		"error de puntería %.1f° · piernas %.1f° (%.2f)" % [err, sway, trail])
	await _reset_gv3()

func _test_e7_jet_damage() -> void:
	await _reset_gv3()
	gv3.zones.repair(1.0)
	await _to_jet()
	await _seconds(gv3.fold_duration + 0.1)
	var pad := gv3.get_pivot(&"Shoulder_R").find_child("Plate_pauldron", true, false) as Node3D
	var src: Vector3 = gv3.global_position + Vector3(20, 5, 0)
	gv3.zones.hit(gv3.max_health * 0.2, gv3.global_position + gv3.global_basis * Vector3(2.4, 5.0, 0.0), src, false)
	var veh := gv3.jet_form.find_child("Model_vehicle", true, false).find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var mat := veh.get_surface_override_material(0) as ShaderMaterial
	var seen: bool = (mat.get_shader_parameter(&"zone_damage") as PackedFloat32Array)[ZoneDamage.ARM_R] > 0.6
	await _back_to_robot()
	await _seconds(gv3.fold_duration + 0.1)
	var missing: bool = gv3.robot_form.visible and not pad.visible
	gv3.zones.repair(1.0)
	_check("E7: el daño por zonas se ve en el caza y la placa perdida en vuelo falta al volver a robot",
		seen and missing and pad.visible, "se ve %s · falta %s · se repara %s" % [seen, missing, pad.visible])
	await _reset_gv3()

## E6: los otros 6 chasis también van modelados. Se mide lo que se VE (el modelo, no el
## esqueleto por código): completos, con placas, dentro de presupuesto y sin piezas sueltas.
func _test_e6_blender_mechs() -> void:
	var bad: Array = []
	var detail: PackedStringArray = []
	for id: String in E4_CHASSIS:
		if id == "gv3":
			continue
		var v: Node3D = ChassisBuilder.build_visual(_chassis(id))
		var form: Node = v.get_node("RobotForm")
		var slots: PackedStringArray = v.get_meta(&"glb_slots", PackedStringArray())
		for s: String in ["head", "torso", "pelvis", "backpack", "upper_arm_l", "upper_arm_r", "forearm_l", "forearm_r",
				"thigh_l", "thigh_r", "shin_l", "shin_r", "foot_l", "foot_r"]:
			if not slots.has(s):
				bad.append([id, "falta", s])
		var plates: int = form.find_children("Plate_*", "MeshInstance3D", true, false).size()
		var dc: int = MeshMerge.surface_count(form)
		var tris: int = 0
		for n: Node in form.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (n as MeshInstance3D).mesh
			for i: int in mesh.get_surface_count():
				var arr: Array = mesh.surface_get_arrays(i)
				tris += ((arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arr[Mesh.ARRAY_INDEX] != null else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
		if plates < 9 or dc > 56 or tris > 26000:
			bad.append([id, "placas", plates, "superficies", dc, "triángulos", tris])
		# Cada pieza toca a la que la sostiene: ni brazos ni cabeza flotando.
		for pair: Array in [["head", "torso"], ["upper_arm_l", "torso"], ["upper_arm_r", "torso"], ["forearm_l", "upper_arm_l"],
				["forearm_r", "upper_arm_r"], ["pelvis", "torso"], ["thigh_l", "pelvis"], ["thigh_r", "pelvis"],
				["shin_l", "thigh_l"], ["shin_r", "thigh_r"], ["foot_l", "shin_l"], ["foot_r", "shin_r"]]:
			var a: AABB = _slot_box(v, pair[0])
			var b: AABB = _slot_box(v, pair[1])
			if a.size == Vector3.ZERO or not a.intersects(b):
				bad.append([id, pair[0], "no toca", pair[1]])
		detail.append("%s %d placas/%d sup/%d tri" % [id, plates, dc, tris])
		v.free()
	_check("E6: los 6 chasis restantes van modelados en Blender, unidos, con placas y en presupuesto (≤ 56 superficies, ≤ 26 k triángulos)",
		bad.is_empty(), "%s · %s" % [bad, ", ".join(detail)])

## Al apuntar, la hombrera sigue al torso: antes giraba con el brazo y quedaba mirando atrás.
func _test_e6_pauldrons_stay() -> void:
	var bad: Array = []
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro"]:
		gv3.apply_chassis(_chassis(id))
		await _reset_gv3(E4_SPOT)
		Input.action_press("fire_primary")
		await _frames(40)
		var spine: Node3D = gv3.get_pivot(&"Spine")
		for s: String in ["L", "R"]:
			var sh: Node3D = gv3.get_pivot(StringName("Shoulder_" + s))
			var plate := sh.find_child("Plate_pauldron", true, false) as Node3D
			var arm: float = rad_to_deg(sh.basis.get_rotation_quaternion().get_angle())
			var up: float = rad_to_deg((plate.global_basis.y.normalized()).angle_to(spine.global_basis.y.normalized()))
			if up > 30.0 or (s == "R" and arm < 45.0):
				bad.append([id, s, "brazo", snappedf(arm, 0.1), "hombrera", snappedf(up, 0.1)])
		Input.action_release("fire_primary")
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	_check("E6: al apuntar, la hombrera queda sobre el hombro (≤ 30°) y no gira con el brazo", bad.is_empty(), str(bad))

func _slot_box(v: Node3D, slot: String) -> AABB:
	var pivot := v.find_child(ModelLibrary.ROBOT_SLOTS[slot], true, false) as Node3D
	var model: Node = pivot.get_node_or_null("Model_" + slot) if pivot != null else null
	var out := AABB()
	if model == null:
		return out
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = ModelLibrary.xform_to(n as Node3D, v) * (n as MeshInstance3D).get_aabb()
		out = box if out.size == Vector3.ZERO else out.merge(box)
	return out

func _test_e5_zone_damage() -> void:
	await _reset_gv3()
	gv3.zones.repair(1.0)
	gv3.rebuild_modifiers()
	var speed: float = gv3.walk_speed
	var pauldron := gv3.get_pivot(&"Shoulder_R").find_child("Plate_pauldron", true, false) as Node3D
	var ws := gv3.get_node("WeaponSystem") as WeaponSystem
	var spread: float = ws.primary_spread_deg
	var arm: Vector3 = gv3.global_position + gv3.global_basis * Vector3(2.4, 5.0, 0.0)
	var leg: Vector3 = gv3.global_position + gv3.global_basis * Vector3(-1.0, 1.5, -0.8)
	var src: Vector3 = gv3.global_position + Vector3(20, 5, 0)
	gv3.zones.hit(gv3.max_health * 0.2, arm, src, false)
	var part_ok: bool = gv3.zones.level[ZoneDamage.ARM_R] > 0.6 and not pauldron.visible and is_equal_approx(ws.primary_spread_deg, spread)
	gv3.zones.hit(gv3.max_health * 0.2, arm, src, false)
	gv3.zones.hit(gv3.max_health * 0.5, leg, src, true)
	await _frames(4)
	var broke: bool = gv3.zones.is_broken(ZoneDamage.ARM_R) and gv3.zones.is_broken(ZoneDamage.LEG_L) and gv3.zones.level[ZoneDamage.LEG_R] == 0.0
	var pen: bool = ws.primary_spread_deg > spread * 2.5 and gv3.walk_speed < speed * 0.9
	gv3.rebuild_modifiers()
	var stable: bool = is_equal_approx(gv3.walk_speed, speed * 0.88)
	var sent: PackedFloat32Array = gv3.hull_materials()[0].get_shader_parameter(&"zone_damage")
	_check("E5 zonas: el golpe castiga la zona tocada, la placa salta, romper penaliza puntería y velocidad sin acumularse",
		part_ok and broke and pen and stable and sent.size() == 6 and sent[ZoneDamage.ARM_R] >= 1.0,
		"parcial %s · rotas %s · dispersión %.2f→%.2f · velocidad %.1f→%.1f · estable %s" % [part_ok, broke, spread, ws.primary_spread_deg, speed, gv3.walk_speed, stable])

func _test_e5_zone_repair_and_death() -> void:
	gv3.zones.repair(1.0)
	await _frames(3)
	var pauldron := gv3.get_pivot(&"Shoulder_R").find_child("Plate_pauldron", true, false) as Node3D
	var fixed: bool = gv3.zones.broken_count() == 0 and pauldron.visible and is_equal_approx(gv3.walk_speed, 17.0)
	# Un golpe sacude el torso y el muelle lo devuelve.
	var pose: MechaPose = gv3.pose()
	pose.flinch(Vector3.RIGHT, 1.2)
	var peak: float = 0.0
	for i: int in 12:
		await _frames(1)
		peak = maxf(peak, absf(pose._twist))
	await _frames(70)
	var calm: float = absf(pose._twist)
	# Muerte: cae a la vista, luego explota; al volver queda recto y reparado.
	var delay: float = gv3.respawn_delay
	gv3.respawn_delay = 0.6
	gv3.take_damage(999999.0, gv3.global_position + Vector3.UP * 4.0, Vector3.ZERO, true, gv3.global_position + Vector3(0, 0, -10))
	# El golpe mortal congela el tiempo un instante: se espera por estado, no por cuadros fijos.
	var falling: bool = false
	var hidden: bool = false
	for i: int in 400:
		await _frames(1)
		falling = falling or (not gv3.alive and gv3.visual.visible and gv3.visual.basis.get_euler().length() > 0.02)
		hidden = hidden or (falling and not gv3.visual.visible)
		if hidden and gv3.alive:
			break
	await _frames(2)
	var back: bool = gv3.alive and gv3.visual.visible and gv3.visual.transform.is_equal_approx(Transform3D.IDENTITY) and gv3.zones.broken_count() == 0
	gv3.respawn_delay = delay
	gv3.invulnerable_time = 0.0
	await _reset_gv3()
	_check("E5 reparación y caída: vuelven placas y stats, el golpe sacude y se amortigua, el mecha se desploma, explota y reaparece recto",
		fixed and peak > 0.04 and calm < 0.02 and falling and hidden and back,
		"reparado %s · sacudida %.3f→%.3f · cae %s · oculto %s · vuelve %s" % [fixed, peak, calm, falling, hidden, back])

## Las partículas nacían antes de recibir velocidad: todas en un punto.
func _test_e5_particles_start() -> void:
	# Sin pantalla no hay posiciones que medir: se comprueba el orden (configurar y DESPUÉS emitir).
	await _frames(100)
	for e: CPUParticles3D in FX._emitters:
		e.emitting = false
	FX.explosion(gv3.global_position + Vector3(0, 3, -20), 4.0)
	var early: int = FX._emitters.filter(func(e: Variant) -> bool: return (e as CPUParticles3D).emitting).size()
	await get_tree().process_frame
	var fast: int = FX._emitters.filter(func(e: Variant) -> bool: return (e as CPUParticles3D).emitting and (e as CPUParticles3D).initial_velocity_max > 1.0).size()
	_check("E5 partículas: el efecto se configura antes de emitir (si no, todas nacen en un punto)", early == 0 and fast >= 3,
		"emitiendo antes %d · con velocidad después %d" % [early, fast])

func _test_e5_style_shaders() -> void:
	var ok: bool = true
	var why: String = ""
	for path: String in ArtStyle.CEL_TARGETS:
		var src: String = (load(path) as Shader).code
		var tail: String = src.substr(src.find("void fragment()"))
		if tail.count("void ") != 1:   # fragment() debe ser la última función: ahí se inyecta la luz
			ok = false
			why += path + " "
		var out: String = ArtStyle._painted_code(src, ArtStyle.CEL_TARGETS[path])
		ok = ok and out.count("{") == out.count("}") and out.contains("toon_common.gdshaderinc")
	_check("E5 estilo cómic: los 5 shaders admiten la inyección de luz sin tocar los originales", ok, why)

# =====================================================================
# E4 parte 2 · FORMA: hombros unidos, faldones, toberas y arranque con masa
# =====================================================================
## Ningún brazo flota: la clavícula sale del pecho y llega a la articulación. Cuello igual.
func _test_e4_shoulders_joined() -> void:
	var merged: bool = ChassisBuilder.merge_enabled
	ChassisBuilder.merge_enabled = false
	var bad: Array = []
	for id: String in E4_CHASSIS:
		if id in ["gv3", "kage_pyro"]:
			continue   # modelados en Blender (el Kage-Pyro se mide en _test_kage_samurai)
		var v: Node3D = ChassisBuilder.build_visual(_chassis(id))
		var spine := v.find_child("Spine", true, false) as Node3D
		var chest := spine.get_node("Chest") as MeshInstance3D
		var half: float = chest.mesh.get_aabb().size.x * 0.5
		var reach: Array[float] = [0.0, 0.0]
		var inner: Array[float] = [99.0, 99.0]
		for c: Node in spine.get_children():
			if not String(c.name).contains("Clavicle") and not (c is MeshInstance3D and (c as MeshInstance3D).mesh.get_aabb().size.y > 0.4 and absf((c as Node3D).rotation_degrees.z - 90.0) < 0.1 and absf((c as Node3D).position.x) > half * 0.5):
				continue
			var mi := c as MeshInstance3D
			var i: int = 0 if mi.position.x < 0.0 else 1
			var h: float = mi.mesh.get_aabb().size.y * 0.5
			reach[i] = maxf(reach[i], absf(mi.position.x) + h)
			inner[i] = minf(inner[i], absf(mi.position.x) - h)
		for i: int in 2:
			var sx: float = absf((v.find_child("Shoulder_L" if i == 0 else "Shoulder_R", true, false) as Node3D).position.x)
			if inner[i] > half * 0.95 or reach[i] < sx - 0.1:
				bad.append([id, i, snappedf(inner[i], 0.01), snappedf(reach[i], 0.01), sx])
		var nk := spine.get_node_or_null("NeckColumn") as MeshInstance3D
		if nk == null or nk.position.y + nk.mesh.get_aabb().size.y * 0.5 < (v.find_child("Neck", true, false) as Node3D).position.y:
			bad.append([id, "cuello"])
		v.free()
	ChassisBuilder.merge_enabled = merged
	_check("Forma: en los 5 chasis por código la clavícula une pecho y brazo, y el cuello une torso y cabeza", bad.is_empty(), "sueltos %s" % [bad])

func _test_e4_skirts_and_nozzles() -> void:
	gv3.apply_chassis(_chassis("sr5"))
	await _reset_gv3(E4_SPOT)
	Input.action_press("move_forward")
	var lift: float = 0.0
	var through: float = 0.0
	for i: int in 60:
		await _frames(1)
		for s: String in ["L", "R"]:
			var sk: float = (gv3.visual.find_child("Skirt_" + s, true, false) as Node3D).rotation.x
			lift = maxf(lift, sk)
			through = maxf(through, gv3.get_pivot(StringName("Hip_" + s)).rotation.x * 0.6 - sk)
	_release_all()
	await _reset_gv3(E4_SPOT)
	Input.action_press("jump_ascend")
	await _frames(40)
	var noz := gv3.visual.find_child("Nozzle_L", true, false) as Node3D
	var down: float = -(noz.global_basis.z.normalized()).y
	var fx_ok: bool = noz.is_ancestor_of(gv3.visual.find_child("ThrusterFX_L", true, false))
	_release_all()
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	_check("Forma: los faldones suben con el muslo y las toberas (con su llama) apuntan abajo al elevarse",
		lift > 0.2 and through < 0.35 and down > 0.35 and fx_ok, "faldón %.2f rad · desfase %.2f · tobera abajo %.2f · llama %s" % [lift, through, down, fx_ok])

## El boost arranca con masa pero recorre lo mismo.
func _test_e4_boost_ramp() -> void:
	await _reset_gv3(E4_SPOT)
	var p0: Vector3 = gv3.global_position
	gv3.state_machine.transition_to(&"QuickBoost")
	var first: float = gv3.horizontal_speed()
	var peak: float = first
	for i: int in 60:
		await _frames(1)
		peak = maxf(peak, gv3.horizontal_speed())
		if gv3.state_machine.current_name() != &"QuickBoost":
			break
	var d: float = p0.distance_to(gv3.global_position)
	_check("Forma: el impulso sube en unos ticks (no de golpe) y conserva su distancia",
		first < peak * 0.7 and absf(d - gv3.boost_distance) < gv3.boost_distance * 0.12, "primer tick %.0f · pico %.0f m/s · %.1f de %.1f m" % [first, peak, d, gv3.boost_distance])

# =====================================================================
# E6: primeros pasos a pie, luego deslizamiento (sprint = más rápido)
# =====================================================================
## Pista libre y armado limpio. Devuelve la máscara para restaurarla al final.
func _e6_start(id: String = "gv3") -> int:
	gv3.apply_chassis(_chassis(id))
	_clear_build(gv3.get_node("Build") as BuildManager)
	var mask: int = await _clear_track()
	await _reset_gv3(E4_SPOT)
	return mask

## Cambios de apoyo (pasos) durante n ticks.
func _e6_steps(n: int) -> int:
	var steps: int = 0
	var was: Array[bool] = [gv3.pose().planted[0], gv3.pose().planted[1]]
	for i: int in n:
		await _frames(1)
		for f: int in 2:
			if gv3.pose().planted[f] and not was[f]:
				steps += 1
			was[f] = gv3.pose().planted[f]
	return steps

func _test_e6_steps_then_skate() -> void:
	var mask: int = await _e6_start()
	Input.action_press(&"move_forward")
	var early: int = await _e6_steps(35)
	var walk_v: float = gv3.horizontal_speed()
	var walking: bool = not gv3.is_skating()
	await _frames(40)
	var late: int = await _e6_steps(45)
	var v: float = gv3.horizontal_speed()
	var sk: bool = gv3.is_skating() and gv3.pose().skate_weight() > 0.95 and gv3.thrust_level() > 0.3
	var en: bool = is_equal_approx(gv3.energy, gv3.max_energy)
	_release_all()
	gv3.collision_mask = mask
	_check("Deslizar: al principio da pasos y luego patina a velocidad completa sin mover los pies ni gastar EN",
		walking and early >= 2 and walk_v < gv3.walk_speed * 0.65 and sk and late == 0 and absf(v - gv3.walk_speed) < 0.5 and en,
		"pasos %d a %.1f m/s · luego pasos %d a %.1f m/s · desliza %s · EN llena %s" % [early, walk_v, late, v, sk, en])

func _test_e6_sprint_skate() -> void:
	var mask: int = await _e6_start()
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))   # pista larga: a esta velocidad E4_SPOT termina en un edificio
	Input.action_press(&"move_forward")
	Input.action_press(&"sprint")
	await _frames(6)
	var at_once: bool = gv3.is_skating()
	var steps: int = await _e6_steps(60)
	var v: float = gv3.horizontal_speed()
	var en: bool = is_equal_approx(gv3.energy, gv3.max_energy)
	Input.action_release(&"sprint")
	await _frames(45)
	var back: float = gv3.horizontal_speed()
	var still: bool = gv3.is_skating()
	_release_all()
	gv3.collision_mask = mask
	_check("Deslizar: con sprint patina de inmediato y más rápido; al soltarlo sigue deslizando a velocidad normal",
		at_once and steps == 0 and absf(v - gv3.walk_speed * MechaController.TOUCH_SPRINT_MULT) < 0.6 and en and still and absf(back - gv3.walk_speed) < 0.6,
		"inmediato %s · pasos %d · %.1f m/s · EN llena %s · al soltar %.1f m/s" % [at_once, steps, v, en, back])

## Al soltar derrapa, vuelve a andar y se queda quieto; invertir el sentido no corta el deslizamiento.
func _test_e6_skid_and_release() -> void:
	var mask: int = await _e6_start()
	Input.action_press(&"move_forward")
	await _frames(90)
	var p0: Vector3 = gv3.global_position
	_release_all()
	await _frames(120)
	var skid: float = p0.distance_to(gv3.global_position)
	var idle: bool = gv3.state_machine.current_name() == &"Idle" and not gv3.is_skating() and gv3.thrust_level() < 0.05
	await _reset_gv3(E4_SPOT)
	Input.action_press(&"move_right")
	await _frames(90)
	Input.action_release(&"move_right")
	Input.action_press(&"move_left")
	var kept: bool = true
	for i: int in 70:
		await _frames(1)
		kept = kept and gv3.is_skating()
	var vx: float = gv3.velocity.x
	_release_all()
	gv3.collision_mask = mask
	_check("Deslizar: al soltar derrapa unos metros y para; invertir el sentido frena y vuelve sin dejar de patinar",
		skid > 3.5 and skid < 8.0 and idle and kept and vx < -gv3.walk_speed * 0.8,
		"derrape %.1f m · quieto %s · invertido %.1f m/s · sin cortes %s" % [skid, idle, vx, kept])

## Los 7: codos y pies correctos patinando, llamas de talón solo al deslizar.
func _test_e6_all_chassis() -> void:
	var bad: Array = []
	var out: Array[String] = []
	for id: String in E4_CHASSIS:
		var mask: int = await _e6_start(id)
		var jets: Array[Node] = gv3.visual.find_children("HeelJet", "Node3D", true, false)
		var off: bool = jets.size() == 2 and jets.all(func(j: Node) -> bool: return not (j as Node3D).visible)
		var rest: float = _e4_world_foot(0).y - gv3.global_position.y
		Input.action_press(&"move_forward")
		Input.action_press(&"sprint")
		await _frames(75)
		var on: bool = jets.size() == 2 and jets.all(func(j: Node) -> bool: return (j as Node3D).visible)
		var worst: float = 0.0
		for f: int in 2:
			worst = maxf(worst, absf(_e4_world_foot(f).y - gv3.global_position.y - rest) / gv3.chassis.height)
		if not off or not on or not gv3.is_skating() or worst > 0.04:
			bad.append([id, off, on, gv3.is_skating(), snappedf(worst, 0.001)])
		out.append("%s %.0f m/s" % [id, gv3.horizontal_speed()])
		_release_all()
		gv3.collision_mask = mask
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	_check("Deslizar: los 7 chasis patinan con los pies en el suelo y llamas de talón solo al deslizar", bad.is_empty(), "%s · %s" % [" · ".join(out), bad])

# =====================================================================
# E7 · Sonido y transformación por etapas
# =====================================================================
func _test_e7_sound_bank() -> void:
	var a: MechaAudio = gv3.audio
	var missing: PackedStringArray = []
	for n: StringName in MechaAudio.BANK:
		if a.variants(n) == 0:
			missing.append(String(n))
	for n: StringName in MechaAudio.LOOPS:
		var p := gv3.audio_root.get_node_or_null(NodePath(n)) as AudioStreamPlayer3D
		if p == null or (p.stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_FORWARD:
			missing.append(String(n))
	var many: bool = a.variants(&"SFX_Footstep") >= 4 and a.variants(&"SFX_FirePrimary") >= 3 and a.variants(&"SFX_ImpactMetal") >= 4
	var on_master: int = 0
	for c: Node in gv3.audio_root.get_children():
		if c is AudioStreamPlayer3D and (c as AudioStreamPlayer3D).bus == &"Master":
			on_master += 1
	# Los buses deben venir del proyecto: creados en ejecución, la web deja Master sin salida (todo mudo).
	var layout := load("res://default_bus_layout.tres") as AudioBusLayout
	var buses_ok: bool = layout != null and layout.get("bus/1/name") == &"SFX" and layout.get("bus/2/name") == &"Ambient" \
		and AudioServer.get_bus_index(&"SFX") == 1 and AudioServer.get_bus_index(&"Ambient") == 2
	_check("E7: todos los sonidos existen, con variantes, bucles y en su bus (los deslizadores de volumen los controlan)",
		missing.is_empty() and many and on_master == 0 and buses_ok,
		"faltan %s · pasos %d · en Master %d · buses del proyecto %s" % [", ".join(missing), a.variants(&"SFX_Footstep"), on_master, buses_ok])

func _test_e7_voice_limit() -> void:
	await _reset_gv3()
	MechaAudio.reset_voices()
	var played: int = 0
	for i: int in 300:
		if MechaAudio.take_voice(StringName("t%d" % i), 0, 5.0):
			played += 1
	var forced: bool = MechaAudio.take_voice(&"importante", 0, 1.0, 1)
	var repeat: bool = MechaAudio.take_voice(&"importante", 500, 1.0, 1)
	MechaAudio.reset_voices()
	# Dos pasos seguidos nunca usan la misma toma.
	var same: int = 0
	var last: int = -1
	for i: int in 12:
		MechaAudio.reset_voices()
		gv3.play_sfx(&"SFX_Footstep")
		var now: int = int(gv3.audio._last_variant[&"SFX_Footstep"])
		same += 1 if now == last else 0
		last = now
	MechaAudio.reset_voices()
	_check("E7: el límite de voces frena a la horda, deja pasar lo importante y no repite la misma toma",
		played <= MechaAudio.VOICES_PC and played > 0 and forced and not repeat and same == 0,
		"sonaron %d de 300 · importante %s · repetición %s · tomas iguales %d" % [played, forced, repeat, same])

func _e7_track(seconds: float, probe: Callable) -> void:
	for i: int in int(ceil(seconds * 60.0)):
		await get_tree().physics_frame
		probe.call()

func _test_e7_fold_stages() -> void:
	await _reset_gv3()
	gv3.fold_duration = 0.95
	MechaAudio.reset_voices()
	gv3.audio.history.clear()
	var shoulder := gv3.get_pivot(&"Shoulder_L")
	var knee := gv3.get_pivot(&"Knee_L")
	var rest_s: Vector3 = shoulder.position
	var rest_k: Vector3 = knee.position
	var open: Array[float] = [0.0]
	await _tap(IN.TRANSFORM)
	await _e7_track(1.1, func() -> void: open[0] = maxf(open[0], minf(rest_s.x - shoulder.position.x, rest_k.y - knee.position.y)))
	var want: Array[StringName] = [&"SFX_TfUnlock", &"SFX_TfServo", &"SFX_TfLegs", &"SFX_TfArms", &"SFX_TfWings", &"SFX_TfJet", &"SFX_TfLock"]
	var got: Array[StringName] = []
	for n: StringName in gv3.audio.history:
		if String(n).begins_with("SFX_Tf"):
			got.append(n)
	var jet_ok: bool = gv3.mode == MechaController.Mode.JET and gv3.jet_form.visible and not gv3.robot_form.visible \
		and gv3.jet_form.scale.is_equal_approx(Vector3.ONE)
	gv3.audio.history.clear()
	await _tap(IN.TRANSFORM)
	await _seconds(1.15)
	var back: Array[StringName] = []
	for n: StringName in gv3.audio.history:
		if String(n).begins_with("SFX_Tf"):
			back.append(n)
	var back_ok: bool = back.size() == 6 and back[0] == &"SFX_TfUnlock" and back[5] == &"SFX_TfStand"
	var rest_ok: bool = shoulder.position.distance_to(rest_s) < 0.01 and knee.position.distance_to(rest_k) < 0.01 \
		and shoulder.scale.is_equal_approx(Vector3.ONE) and gv3.mode == MechaController.Mode.ROBOT
	gv3.fold_duration = 0.6
	_check("E7: la transformación separa y encaja las piezas, y cada etapa suena en orden (ida y vuelta)",
		got == want and open[0] > 0.2 and jet_ok and back_ok and rest_ok,
		"ida %s · vuelta %s · apertura %.2f · caza %s · reposo %s" % [str(got), str(back), open[0], jet_ok, rest_ok])

func _test_e7_heli_fold() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	await _m9()
	gv3.fold_duration = 0.95
	MechaAudio.reset_voices()
	gv3.audio.history.clear()
	var rig := gv3.robot_form.get_node("Rig") as Node3D
	var seen: Dictionary = {"shrunk": false, "tilt": 0.0, "both": false}
	await _tap(IN.GUARDIAN)
	await _e7_track(1.1, func() -> void:
		seen.shrunk = seen.shrunk or gv3.robot_form.scale.x < 0.99
		seen.tilt = minf(seen.tilt, rig.rotation.x)
		seen.both = seen.both or (gv3.robot_form.visible and gv3.heli_form.visible))
	var heli_ok: bool = gv3.is_heli_form() and gv3.heli_form.visible and not gv3.robot_form.visible and not gv3.is_folding() \
		and gv3.is_rotor_deployed() and (gv3._heli_rotor.scale - Vector3.ONE).length() < 0.01
	var gun := gv3.heli_form.find_child("HeliGun_L", true, false) as Node3D
	var gun_ok: bool = absf(gun.position.x + 3.2) < 0.01 and gun.visible
	var rotor_snd: bool = gv3.audio.history.has(&"SFX_TfRotor")
	await _tap(IN.TRANSFORM)
	await _seconds(1.2)
	var back: bool = gv3.mode == MechaController.Mode.ROBOT and gv3.robot_form.visible and not gv3.heli_form.visible and rig.rotation.length() < 0.001
	gv3.apply_chassis(_chassis("gv3"))
	gv3.fold_duration = 0.6
	await _frames(3)
	_check("E7: el M-9 se pliega en helicóptero por piezas (sin encogerse), arranca el rotor y vuelve a robot",
		not seen.shrunk and seen.tilt < -1.4 and seen.both and heli_ok and gun_ok and rotor_snd and back,
		"encoge %s · cabeceo %.2f · conviven %s · heli %s · armas %s · rotor suena %s · vuelve %s" % [seen.shrunk, seen.tilt, seen.both, heli_ok, gun_ok, rotor_snd, back])

func _test_e7_loops() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	gv3.apply_chassis(_chassis("sr5"))
	await _frames(5)
	var eng := gv3.audio_root.get_node("SFX_EngineLoop") as AudioStreamPlayer3D
	var idle_off: bool = not eng.playing
	await _tap(IN.TRANSFORM)
	await _seconds(0.8)
	var on: bool = eng.playing
	var p0: float = eng.pitch_scale
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(1.0)
	Input.action_release(IN.MOVE_FORWARD)
	var revs: bool = eng.pitch_scale > p0 + 0.1
	await _tap(IN.TRANSFORM)
	await _seconds(1.2)
	var off: bool = not eng.playing
	gv3.apply_chassis(_chassis("gv3"))
	_check("E7: el motor del vehículo arranca, sube de tono con la velocidad y se apaga al volver a robot",
		idle_off and on and revs and off, "robot %s · en marcha %s · sube %.2f → %s · se apaga %s" % [idle_off, on, p0, revs, off])
	await _reset_gv3()

# =====================================================================
# E8 · El vehículo es el robot plegado (VehicleMorph)
# =====================================================================
func _test_e8_same_figure() -> void:
	var ok: bool = true
	var detail: PackedStringArray = []
	for id: StringName in VehicleMorph.SPECS:
		var d := _chassis(String(id))
		for fname: String in VehicleMorph.SPECS[id]:
			var v := ChassisBuilder.build_visual(d)
			var hull := v.get_node("%s/Model_%s/HullMerged" % ["HeliForm/HeliBody" if fname == "heli" else "JetForm/Airframe", fname]) as MeshInstance3D
			var inv: Transform3D = (v.get_node("VehicleKit") as Node3D).transform.affine_inverse()
			var box := AABB()
			var verts: int = 0
			for mi: MeshInstance3D in VehicleBaker.pieces(v, d, fname):
				var t: Transform3D = inv * ModelLibrary.xform_to(mi, v)
				for i: int in mi.mesh.get_surface_count():
					var pts: PackedVector3Array = mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
					for q: Vector3 in pts:
						box = AABB(t * q, Vector3.ZERO) if verts == 0 else box.expand(t * q)
						verts += 1
			var baked: int = 0
			for i: int in hull.mesh.get_surface_count():
				baked += hull.mesh.surface_get_array_len(i)
			var b: AABB = hull.mesh.get_aabb()
			var gap: float = maxf((box.position - b.position).length(), (box.end - b.end).length())
			# Ruedas: la suelta del vehículo cae donde quedó la que salió del robot.
			var wheel_gap: float = 0.0
			for w: Node in v.get_node("JetForm").find_children("Wheel_*", "Node3D", true, false):
				if fname == "vehicle":
					var src := v.get_node("VehicleKit/vehicle_W" + String(w.name).trim_prefix("Wheel_")) as Node3D
					wheel_gap = maxf(wheel_gap, ModelLibrary.xform_to(w as Node3D, v).origin.distance_to(ModelLibrary.xform_to(src, v).origin))
			ok = ok and gap < 0.05 and verts == baked and wheel_gap < 0.02 and hull.mesh.get_surface_count() <= 4
			detail.append("%s/%s %.3f m, %d/%d, rueda %.3f" % [id, fname, gap, verts, baked, wheel_gap])
			v.free()
	_check("E8: robot plegado y vehículo horneado son la misma figura (si falla: volver a hornear con tools/bake_vehicles.tscn)", ok, " · ".join(detail))

func _test_e8_no_shrink() -> void:
	var ok: bool = true
	var detail: PackedStringArray = []
	for id: StringName in VehicleMorph.SPECS:
		var d := _chassis(String(id))
		var v := ChassisBuilder.build_visual(d)
		var f := TransformFold.create(v, d.height, 3.0, d.vehicle)
		var rest: Dictionary = {}
		for n: Node in v.get_node("RobotForm/Rig").find_children("*", "Node3D", true, false):
			rest[n] = (n as Node3D).transform
		var worst: float = 0.0
		for form: int in (2 if VehicleMorph.SPECS[id].has("heli") else 1):
			for i: int in 21:
				f.apply(0.0 if form == 1 else i / 20.0, i / 20.0 if form == 1 else 0.0)
				for n: Node3D in rest:
					worst = maxf(worst, ((rest[n] as Transform3D).basis.get_scale() - n.transform.basis.get_scale()).abs().length())
		f.reset()
		var back: bool = true
		for n: Node3D in rest:
			back = back and n.transform.is_equal_approx(rest[n])
		var hidden: bool = true
		for n: Node in v.get_node("VehicleKit").get_children():
			hidden = hidden and not (n as Node3D).visible
		ok = ok and worst < 0.01 and back and hidden
		detail.append("%s escala %.3f vuelve %s oculto %s" % [id, worst, back, hidden])
		v.free()
	_check("E8: ninguna pieza del robot encoge al transformarse y todo vuelve a su sitio", ok, " · ".join(detail))

func _test_e8_ingame() -> void:
	var ok: bool = true
	var detail: PackedStringArray = []
	for id: StringName in VehicleMorph.SPECS:
		await _reset_gv3(Vector3(20.0, 0.0, 100.0))
		gv3.apply_chassis(_chassis(String(id)))
		await _frames(5)
		await _tap(IN.TRANSFORM)
		await _seconds(gv3.fold_duration + 0.3)
		var w := gv3.get_node("WeaponSystem") as WeaponSystem
		var ml := w._muzzles.get(&"JetMuzzle_L") as Node3D
		var mr := w._muzzles.get(&"JetMuzzle_R") as Node3D
		var front: bool = ml != null and mr != null and gv3.visual.to_local(ml.global_position).x < 0.0 and gv3.visual.to_local(mr.global_position).x > 0.0
		var one: bool = gv3.jet_form.visible and not gv3.robot_form.visible and not gv3.is_folding()
		await _tap(IN.TRANSFORM)
		await _seconds(gv3.fold_duration + 0.3)
		var back: bool = gv3.robot_form.visible and not gv3.jet_form.visible and gv3.mode == MechaController.Mode.ROBOT
		ok = ok and front and one and back
		detail.append("%s bocas %s forma %s vuelve %s" % [id, front, one, back])
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	_check("E8: en partida los 5 pasan a vehículo y vuelven, con una boca de fuego a cada lado", ok, " · ".join(detail))


# =====================================================================
# Comandos: una sola lista (MoveList) para panel, COMBOS y guía táctil
# =====================================================================
const PCD := MoveList.Device.PC
const PAD := MoveList.Device.PAD
const TCH := MoveList.Device.TOUCH

func _all_chassis() -> Array[ChassisData]:
	return (main.get_node("HUD") as HUD).chassis_options()

func _find_move(c: ChassisData, name: String) -> Dictionary:
	for m: Dictionary in MoveList.moves(c):
		if m.name == name:
			return m
	return {}

## Los 7 robots tienen las 4 categorías y ningún movimiento queda sin botón o sin texto en ningún control.
func _test_cmd_lists() -> void:
	var bad: PackedStringArray = []
	var total: int = 0
	for preset: int in [TouchLayout.Preset.CLASSIC, TouchLayout.Preset.MOBA]:
		Settings.touch_layout.apply_preset(preset as TouchLayout.Preset)
		for c: ChassisData in _all_chassis():
			var cats: Dictionary = {}
			for m: Dictionary in MoveList.moves(c):
				total += 1
				cats[m.cat] = true
				if String(m.name) == "" or String(m.desc) == "":
					bad.append("%s/%s sin texto" % [c.id, m.name])
				for d: int in 3:
					for t: Dictionary in MoveList.tokens(m.seq, d as MoveList.Device, c):
						for ch: String in String(t.get("pre", "")) + String(t.t) + String(t.get("post", "")) + String(m.name) + String(m.desc) + String(m.stat):
							if not ThemeDB.fallback_font.has_char(ch.unicode_at(0)):
								bad.append("%s/%s: la fuente web no tiene «%s»" % [c.id, m.name, ch])
						if String(t.t).strip_edges() == "" or String(t.t) == "?":
							bad.append("%s/%s/%d sin botón" % [c.id, m.name, d])
			if cats.size() != 4:
				bad.append("%s: %d categorías" % [c.id, cats.size()])
			for f: int in 3:
				for r: Array in MoveList.live_rows(c, f):
					if String(r[1]) == "":
						bad.append("%s fila vacía" % c.id)
	Settings.touch_layout.apply_preset(TouchLayout.Preset.CLASSIC)
	_check("Comandos: los 7 robots tienen básicos, combos, especiales y transformación, con botón y explicación en PC, mando y celular",
		bad.is_empty() and _all_chassis().size() == 7, "%d movimientos · problemas %s" % [total, bad])

## Las teclas salen del Input Map: al cambiar una, cambia en la lista.
func _test_cmd_from_input_map() -> void:
	PadGlyphs.force_style = PadGlyphs.Style.XBOX
	var c := load("res://data/chassis/gv3.tres") as ChassisData
	var fin: Array = _find_move(c, "Remate").seq
	var pc: String = MoveList.tokens_text(fin, PCD, c)
	var pad: String = MoveList.tokens_text(fin, PAD, c)
	var third: String = MoveList.tokens_text([[IN.GUARDIAN, MoveList.TAP]], PAD, c)
	var dash: String = MoveList.tokens_text([[IN.QUICK_BOOST, MoveList.TAP]], PAD, c)
	var old: Array[InputEvent] = InputMap.action_get_events(IN.SPECIAL)
	InputMap.action_erase_events(IN.SPECIAL)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_K
	InputMap.action_add_event(IN.SPECIAL, ev)
	var moved: String = MoveList.tokens_text([[IN.SPECIAL, MoveList.TAP]], PCD, c)
	InputMap.action_erase_events(IN.SPECIAL)
	for e: InputEvent in old:
		InputMap.action_add_event(IN.SPECIAL, e)
	PadGlyphs.force_style = -1
	_check("Comandos: se leen del mapa de teclas (F, F, F, mantener F · X, X, X, Y · LB + L3 · B ×2) y siguen un cambio de tecla",
		pc == "F, F, F, MANTENER F" and pad == "X, X, X, Y" and third == "LB + L3" and dash == "B ×2" and moved == "K",
		"%s · %s · %s · %s · %s" % [pc, pad, third, dash, moved])

func _test_cmd_panel() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	var hud := main.get_node("HUD") as HUD
	if hud.is_picker_open():
		hud._close_picker()
	await _frames(3)
	var p: CommandPanel = hud.command_panel
	var robot: String = p.row_text(&"special")
	gv3.complete_transform(MechaController.Mode.JET)
	await _frames(3)
	var jet: String = p.row_text(&"special")
	hud._pad_active = true
	await _frames(3)
	var pad: bool = p.device == PAD and p.row_text(&"special").contains("RB")
	hud._pad_active = false
	Settings.show_hints = false
	await _frames(3)
	var off: bool = not p.visible
	Settings.show_hints = true
	await _frames(3)
	# No tapa ni se sale: entre el radar y el contador de combo (medido en el HUD real).
	var top: float = p.position.y
	var limit: float = hud._combo_label.position.y + 4.0
	var fits: bool = p.visible
	for c: ChassisData in _all_chassis():
		for f: int in 3:
			var rows: int = MoveList.live_rows(c, f).size()
			fits = fits and top + CommandPanel.TITLE_H + rows * CommandPanel.ROW + 8.0 <= limit
	fits = fits and top >= hud.visor.radar().position.y + hud.visor.radar().size.y
	gv3.complete_transform(MechaController.Mode.ROBOT)
	await _frames(3)
	_check("Comandos en partida: el panel cambia con la forma y con el mando, se apaga en Ajustes y cabe en pantalla",
		robot.contains("Barrena") and jet.contains("Cañón de riel") and pad and off and fits,
		"robot «%s» · caza «%s» · mando %s · apagado %s · cabe %s (arriba %.0f, límite %.0f, radar hasta %.0f)" % [robot, jet, pad, off, fits,
			top, limit, hud.visor.radar().position.y + hud.visor.radar().size.y])

func _test_cmd_moves_screen() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	var pm := main.get_node("PauseMenu") as PauseMenu
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_F1
	ev.pressed = true
	pm._unhandled_input(ev)
	await get_tree().process_frame
	await get_tree().process_frame
	var v: MovesView = pm.moves_view
	var opened: bool = pm.is_open() and v.is_visible_in_tree() and v.chassis_list[v.index].id == gv3.chassis.id
	var n_combo: int = v._list.get_child_count()
	v.set_cat(MoveList.Cat.SPECIAL)
	var n_special: int = v._list.get_child_count()
	v.step_robot(1)
	var next: bool = v.chassis_list[v.index].id != gv3.chassis.id
	# Arrastrar el dedo hacia arriba baja la lista hasta el último movimiento.
	v.set_cat(MoveList.Cat.BASIC)
	await get_tree().process_frame
	await get_tree().process_frame
	var dg := InputEventScreenDrag.new()
	dg.position = v._scroll.get_global_rect().get_center()
	dg.relative = Vector2(0.0, -4000.0)
	v._input(InputEventScreenTouch.new())
	v._input(dg)
	await get_tree().process_frame
	var last := v._list.get_child(v._list.get_child_count() - 1) as Control
	next = next and v._scroll.scroll_vertical > 0 and last.get_global_rect().end.y <= v._scroll.get_global_rect().end.y + 2.0
	v.set_device(PAD)
	await get_tree().process_frame
	await get_tree().process_frame
	# Ningún botón ni fila se sale del ancho de la lista.
	var inside: bool = true
	for c: int in v.chassis_list.size():
		v.step_robot(1)
		for k: int in 4:
			v.set_cat(k as MoveList.Cat)
			for d: int in 3:
				v.set_device(d as MoveList.Device)
				await get_tree().process_frame
				var lim: Rect2 = v._scroll.get_global_rect()
				for row: Node in v._list.get_children():
					var r: Rect2 = (row as Control).get_global_rect()
					inside = inside and r.position.x >= lim.position.x - 1.0 and r.end.x <= lim.end.x + 1.0
	pm._unhandled_input(ev)
	await get_tree().process_frame
	var closed: bool = not pm.is_open() and not get_tree().paused
	_check("COMBOS: F1 la abre en el robot actual y la cierra; categorías, robot y control cambian la lista y nada se corta",
		opened and n_combo == 8 and n_special >= 4 and next and inside and closed,
		"abre %s · combos %d · especiales %d · otro robot %s · dentro %s · cierra %s" % [opened, n_combo, n_special, next, inside, closed])

func _test_cmd_touch_guide() -> void:
	Settings.touch_layout.apply_preset(TouchLayout.Preset.MOBA)
	var tc := _tc_on()
	await _frames(3)
	tc.begin_guide()
	var paused: bool = get_tree().paused and tc.guide_open
	var rows: Array = tc.guide_rows()
	var all_text: bool = rows.size() >= 10
	for r: Array in rows:
		all_text = all_text and String(r[2]) != "" and String(r[3]) != ""
	# El cuadro no tapa botones y ningún texto se corta (20:9 y 16:9 usan la misma cuenta).
	var why: PackedStringArray = []
	var box: Rect2 = tc.guide_box(rows.size())
	var u: float = box.size.x / TouchControls.GUIDE_W
	for b: Dictionary in tc._buttons:
		if tc._button_visible(b):
			if box.grow(float(b.r) - 2.0).has_point(b.pos):
				why.append("tapa %s" % b.id)
	for r: Array in rows:
		if ThemeDB.fallback_font.get_string_size(r[3], HORIZONTAL_ALIGNMENT_LEFT, -1, int(20 * u)).x > box.size.x - 250.0 * u:
			why.append("corta «%s»" % r[3])
	var col: Control = (main.get_node("PauseMenu") as PauseMenu)._moves_btn.get_parent()
	if col.get_combined_minimum_size().y > 580.0:
		why.append("la columna de pausa mide %d" % int(col.get_combined_minimum_size().y))
	all_text = all_text and why.is_empty()
	tc._guide_ms -= 1000
	_touch(0, Vector2(900, 500), true)
	_touch(0, Vector2(900, 500), false)
	var closed: bool = not tc.guide_open and not get_tree().paused
	_tc_off()
	Settings.touch_layout.apply_preset(TouchLayout.Preset.CLASSIC)
	await _frames(3)
	_check("Guía del celular: pausa el juego, explica cada botón visible y se cierra al tocar",
		paused and all_text and closed, "pausa %s · filas %d con texto %s · cierra %s · %s" % [paused, rows.size(), all_text, closed, ", ".join(why)])

func _test_cmd_touch_brake() -> void:
	var seen: Dictionary = {}
	for preset: int in [TouchLayout.Preset.CLASSIC, TouchLayout.Preset.MOBA]:
		await _ground_vehicle("m9_valkyr")
		Settings.touch_layout.apply_preset(preset as TouchLayout.Preset)
		var tc := _tc_on()
		await _frames(3)
		tc._layout()
		var label: String = ""
		for b: Dictionary in tc._buttons:
			if b.id == &"descend" and tc._button_visible(b):
				label = b.label
		var p: Vector2 = _btn_pos(tc, &"descend")
		_touch(3, p, true)
		await _frames(2)
		var on: bool = Input.is_action_pressed(IN.DESCEND)
		_touch(3, p, false)
		await _frames(2)
		seen[preset] = label == "FRENO" and on and not Input.is_action_pressed(IN.DESCEND)
		_tc_off()
		await _end_ground_vehicle()
	Settings.touch_layout.apply_preset(TouchLayout.Preset.CLASSIC)
	_check("Celular: los vehículos de tierra tienen botón FRENO (Clásico y MOBA)", not seen.values().has(false) and seen.size() == 2, str(seen))

## TITÁN-01 solo tiene 2 ligeros: el remate sale igual tras el tercero seguido.
func _test_cmd_titan_finisher() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	var before: ChassisData = gv3.chassis
	gv3.apply_chassis(load("res://data/chassis/titan01.tres") as ChassisData)
	await _frames(20)
	var m := gv3.get_node("MeleeSystem") as MeleeSystem
	var labels: PackedStringArray = []
	for hits: int in [1, 2, 3]:
		gv3.state_machine.transition_to(&"Idle")
		await _seconds(1.0)
		for i: int in hits:
			m.begin_swing(m.combo_step(m.next_combo_index()), m.next_combo_index(), false)
			m.end_swing(m.next_combo_index(), true)
		labels.append(m.resolve(&"heavy")[1])
	gv3.apply_chassis(before)
	await _reset_gv3()
	_check("TITÁN-01: un ligero o dos + pesado = lanzador; tres + pesado = remate, como en los demás",
		labels == PackedStringArray(["launcher", "launcher", "finisher"]), str(labels))

func _pad(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var ev := InputEventJoypadButton.new()
		ev.button_index = button
		ev.pressed = down
		Input.parse_input_event(ev)
		await _frames(3)
		await get_tree().process_frame

## Solo con el mando: elegir robot en el hangar, entrar en COMBOS desde la pausa y volver con B.
func _test_pad_menus() -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	var hud := main.get_node("HUD") as HUD
	var pm := main.get_node("PauseMenu") as PauseMenu
	var before: ChassisData = gv3.chassis
	hud.open_hangar_screen()
	while hud.hangar_screen.is_loading():
		await get_tree().process_frame
	await _frames(5)
	await _pad(JOY_BUTTON_DPAD_DOWN)
	var want: ChassisData = hud.hangar_screen.selected_chassis()
	await _pad(JOY_BUTTON_A)
	var limit: int = 300   # pantalla «CARGANDO»
	while hud.is_hangar_screen_open() and limit > 0:
		limit -= 1
		await _frames(1)
	await _frames(10)
	var chosen: bool = not hud.is_hangar_screen_open() and gv3.chassis.id == want.id and want.id != before.id
	await _pad(JOY_BUTTON_START)
	var paused: bool = pm.is_open()
	await _pad(JOY_BUTTON_DPAD_DOWN)
	await _pad(JOY_BUTTON_A)
	var combos: bool = pm.moves_view.is_visible_in_tree() and pm.moves_view.device == PAD
	var i0: int = pm.moves_view.index
	await _pad(JOY_BUTTON_RIGHT_SHOULDER)
	var next: bool = pm.moves_view.index != i0
	await _pad(JOY_BUTTON_DPAD_DOWN)
	var row: bool = pm.moves_view._list.is_ancestor_of(get_viewport().gui_get_focus_owner())
	await _pad(JOY_BUTTON_B)
	var back: bool = pm.is_open() and (pm._pages["main"] as Control).visible
	await _pad(JOY_BUTTON_B)
	var closed: bool = not pm.is_open()
	if hud.director != null:
		hud.director.phase = WaveDirector.Phase.IDLE
	hud._pad_active = false
	gv3.apply_chassis(before)
	await _reset_gv3()
	_check("Mando en menús: A elige en el hangar y abre COMBOS desde la pausa, RB cambia de robot, la cruceta entra en la lista y B vuelve",
		chosen and paused and combos and next and row and back and closed,
		"elige %s · pausa %s · combos %s · RB %s · fila %s · atrás %s · cierra %s" % [chosen, paused, combos, next, row, back, closed])

# =====================================================================
# Visor, espada y escudo, vuelo a la mira, enemigos nuevos y cabina (12-25)
# =====================================================================
func _test_arcade_suite() -> void:
	await _test_visor()
	await _test_loadout_swap()
	await _test_shield_block()
	await _test_shield_perfect()
	await _test_flight_aim_turbo()
	await _test_drone_and_guard()
	await _test_cockpit_view()

func _test_visor() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 60.0))
	var hud := main.get_node("HUD") as HUD
	if hud.is_picker_open():
		hud._close_picker()
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	var R := VisorHUD.Radar
	var o := Vector3.ZERO
	var ahead: Vector2 = R.project(o, Vector3(0, 0, -50), 0.0, 100.0)
	var right: Vector2 = R.project(o, Vector3(50, 0, 0), 0.0, 100.0)
	# Girado 90° a la izquierda (mira a −X): lo que está en −X queda arriba.
	var turned: Vector2 = R.project(o, Vector3(-50, 0, 0), PI * 0.5, 100.0)
	var edge: Vector2 = R.project(o, Vector3(0, 0, 900), 0.0, 100.0)
	var map_ok: bool = ahead.is_equal_approx(Vector2(0, -0.5)) and right.is_equal_approx(Vector2(0.5, 0)) \
		and turned.is_equal_approx(Vector2(0, -0.5)) and absf(edge.length() - 1.0) < 0.001
	var names: PackedStringArray = []
	for f: Dictionary in hud.visor.forms():
		names.append(f.name)
	var forms_ok: bool = ",".join(names) == "CAZA,GUARDIÁN,ROBOT"
	gv3.apply_chassis(_chassis("titan_v"))
	await _frames(3)
	var forms2: int = hud.visor.forms().size()
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	var old: int = hud.director.score
	hud.director.score = 900
	var score_ok: bool = hud.visor.score_text() == "000900"
	hud.director.score = old
	var dots: Dictionary = hud.visor.radar().counts
	_check("Visor: el radar gira con la vista y sujeta lo lejano al borde; barra de formas por robot; puntaje de seis cifras",
		map_ok and forms_ok and forms2 == 2 and score_ok,
		"radar %s %s %s %s · formas %s · TITÁN-V %d · puntaje %s · puntos %s" % [ahead, right, turned, edge, names, forms2, score_ok, dots])

func _test_loadout_swap() -> void:
	await _reset_gv3(Vector3(-40.0, 0.0, 95.0))
	var l: Loadout = gv3.loadout
	var ws := gv3.get_node("WeaponSystem") as WeaponSystem
	l.set_loadout(Loadout.Set.GUNS)
	l.refill()
	await _tap(IN.SWAP_ARMS)
	await _frames(3)
	var blade: bool = l.blade_active() and l._root.visible
	ws.heat = 0.0
	ws._secondary_cd = 0.0
	await _tap(IN.FIRE_PRIMARY)
	var swung: bool = false
	for i: int in 8:
		await _frames(1)
		swung = swung or gv3.state_machine.current_name() == &"MeleeAttack"
	await _seconds(0.9)
	Input.action_press(IN.FIRE_PRIMARY)
	var charged: bool = false
	for i: int in 45:
		await _frames(1)
		charged = charged or (gv3.state_machine.current_name() == &"MeleeAttack" and gv3.virtual_heavy)
	Input.action_release(IN.FIRE_PRIMARY)
	await _seconds(1.4)
	Input.action_press(IN.FIRE_SECONDARY)
	await _seconds(0.3)
	var up: bool = l.raised and l.guard_k > 0.95
	var no_shots: bool = ws.heat == 0.0 and ws._secondary_cd <= 0.0
	Input.action_release(IN.FIRE_SECONDARY)
	await _frames(20)
	# En vehículo los clics vuelven a disparar; al volver a robot sigue la espada.
	gv3.complete_transform(MechaController.Mode.JET)
	await _frames(3)
	var jet_guns: bool = not l.blade_active()
	gv3.complete_transform(MechaController.Mode.ROBOT)
	await _frames(3)
	var kept: bool = l.blade_active()
	await _tap(IN.SWAP_ARMS)
	await _frames(3)
	await _tap(IN.FIRE_PRIMARY)
	var shoots: bool = false
	for i: int in 40:   # el brazo sube y apunta antes de disparar (WeaponSystem.ARM_WAIT)
		await _frames(1)
		shoots = shoots or ws.heat > 0.0
	var codec: Dictionary = NetCodec.decode(NetCodec.encode({"mechas": [{"blade": true, "shield": true}, {"overheated": true}]}))
	var net_ok: bool = codec.mechas[0].blade and codec.mechas[0].shield and not codec.mechas[1].blade and codec.mechas[1].overheated \
		and NetInput.BUTTONS.has(IN.SWAP_ARMS)
	_check("Equipo: G alterna dos armas y espada con escudo; clic corta, mantener carga, clic derecho cubre y no dispara; en vehículo y red funciona",
		blade and swung and charged and up and no_shots and jet_guns and kept and shoots and net_ok,
		"espada %s · corte %s · pesado %s · escudo %s · sin disparos %s · vehículo %s · conserva %s · dispara al volver %s · red %s" % [
			blade, swung, charged, up, no_shots, jet_guns, kept, shoots, net_ok])

func _test_shield_block() -> void:
	await _reset_gv3(Vector3(-40.0, 0.0, 95.0))
	var l: Loadout = gv3.loadout
	l.set_loadout(Loadout.Set.BLADE)
	l.refill()
	gv3.invulnerable_time = 0.0
	Input.action_press(IN.FIRE_SECONDARY)
	await _seconds(0.6)   # pasada la ventana de bloqueo justo
	var fwd: Vector3 = -gv3.global_basis.z
	var hp0: float = gv3.health
	gv3.take_damage(60.0, gv3.global_position + fwd * 2.0, -fwd * 10.0, false, gv3.global_position + fwd * 20.0)
	var front_ok: bool = gv3.health == hp0 and l.shield < 1.0 and l.charge > 0.0
	gv3.take_damage(60.0, gv3.global_position - fwd * 2.0, fwd * 2.0, false, gv3.global_position - fwd * 20.0)
	var back_ok: bool = gv3.health < hp0
	# Al bajar con carga suelta la onda.
	var z: Zombie = await _spawn_zombie("runner", gv3.global_position + fwd * 9.0)
	z.health = 5000.0
	z.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(2)
	l.charge = 0.8
	var zhp: float = z.health
	Input.action_release(IN.FIRE_SECONDARY)
	await _frames(3)
	var wave_ok: bool = z.health < zhp - 100.0 and l.charge == 0.0
	z.queue_free()
	# Rotura: deja pasar parte del golpe y no se puede cubrir hasta rearmarse.
	Input.action_press(IN.FIRE_SECONDARY)
	await _seconds(0.6)
	hp0 = gv3.health
	fwd = -gv3.global_basis.z
	l.shield = 0.05
	gv3.take_damage(100.0, gv3.global_position + fwd * 2.0, Vector3.ZERO, true, gv3.global_position + fwd * 20.0)
	var broke: bool = l.is_broken() and not l.raised and gv3.health < hp0 and gv3.health > hp0 - 60.0
	await _frames(10)
	var stays: bool = not l.raised
	l.broken_t = 0.01
	await _seconds(0.3)
	var back: bool = l.raised and l.shield >= 0.5
	Input.action_release(IN.FIRE_SECONDARY)
	await _frames(5)
	l.set_loadout(Loadout.Set.GUNS)
	l.refill()
	gv3.health = gv3.max_health
	_check("Escudo: para solo el frente, se gasta, acumula y suelta una onda; se rompe y se rearma",
		front_ok and back_ok and wave_ok and broke and stays and back,
		"frente %s · espalda %s · onda %s · rotura %s · sin escudo %s · rearmado %s" % [front_ok, back_ok, wave_ok, broke, stays, back])

func _test_shield_perfect() -> void:
	await _reset_gv3(Vector3(-40.0, 0.0, 95.0))
	var l: Loadout = gv3.loadout
	l.set_loadout(Loadout.Set.BLADE)
	l.refill()
	gv3.invulnerable_time = 0.0
	await _seconds(0.5)
	var fwd: Vector3 = -gv3.global_basis.z
	var z: Zombie = await _spawn_zombie("spitter", gv3.global_position + fwd * 30.0)
	z.health = 5000.0
	z._attack_cd = 99.0
	await _frames(3)
	var hp0: float = gv3.health
	var zhp: float = z.health
	Input.action_press(IN.FIRE_SECONDARY)
	await _frames(9)   # subido, aún dentro de la ventana
	Projectile.fire(z, gv3.global_position + fwd * 6.0 + Vector3.UP * 4.0, -fwd, 200.0, {
		"damage": 40.0, "mask": CollisionLayers.ENEMY_PROJECTILE_MASK, "lifetime": 1.0})
	await _seconds(0.6)
	var reflected: bool = l.perfect_count > 0 and gv3.health == hp0 and l.shield == 1.0 and z.health < zhp
	z.queue_free()
	Input.action_release(IN.FIRE_SECONDARY)
	await _seconds(0.5)
	# Cuerpo a cuerpo: el que golpea queda aturdido.
	var r: Zombie = await _spawn_zombie("runner", gv3.global_position + fwd * 5.0)
	r.health = 5000.0
	Input.action_press(IN.FIRE_SECONDARY)
	await _frames(9)
	var n0: int = l.perfect_count
	fwd = -gv3.global_basis.z
	gv3.take_damage(12.0, gv3.global_position + fwd, Vector3.ZERO, false, r.global_position)
	var stunned: bool = l.perfect_count == n0 + 1 and (r.state == Zombie.Z.STAGGER or r.is_broken())
	# Subir y bajar sin parar no regala ventanas.
	Input.action_release(IN.FIRE_SECONDARY)
	await _frames(3)
	Input.action_press(IN.FIRE_SECONDARY)
	await _frames(9)
	var no_spam: bool = l.raised and not l.in_perfect_window()
	Input.action_release(IN.FIRE_SECONDARY)
	r.queue_free()
	await _frames(5)
	l.set_loadout(Loadout.Set.GUNS)
	l.refill()
	_check("Bloqueo justo: devuelve el proyectil a quien disparó y aturde al que golpea; machacar el botón no sirve",
		reflected and stunned and no_spam, "devuelto %s · aturdido %s · sin abuso %s" % [reflected, stunned, no_spam])

func _test_flight_aim_turbo() -> void:
	await _reset_gv3(Vector3(-60.0, 0.0, 95.0))
	_clear_track()
	gv3.complete_transform(MechaController.Mode.JET)
	gv3.global_position.y = 18.0
	gv3.state_machine.transition_to(&"FlightMode")
	await _frames(5)
	var y0: float = gv3.global_position.y
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(0.8)
	var level: float = absf(gv3.global_position.y - y0)
	gv3.camera_rig.pitch = deg_to_rad(35.0)
	await _seconds(0.7)
	var climbed: float = gv3.global_position.y - y0
	Input.action_release(IN.MOVE_FORWARD)
	# Picar contra el suelo: recoge solo.
	gv3.global_position = Vector3(-60.0, 14.0, 95.0)
	gv3.velocity = Vector3.ZERO
	gv3.camera_rig.pitch = deg_to_rad(-55.0)
	Input.action_press(IN.MOVE_FORWARD)
	var low: float = 99.0
	for i: int in 70:
		await _frames(1)
		low = minf(low, gv3.global_position.y)
	Input.action_release(IN.MOVE_FORWARD)
	# Turbo: más rápido y gasta energía.
	var top: Array[float] = [0.0, 0.0]
	for k: int in 2:
		gv3.global_position = Vector3(-60.0, 30.0, 105.0)
		gv3.velocity = Vector3.ZERO
		gv3.camera_rig.pitch = 0.0
		gv3.energy = gv3.max_energy
		Input.action_press(IN.MOVE_FORWARD)
		if k == 1:
			Input.action_press(IN.SPRINT)
		for i: int in 110:
			await _frames(1)
			top[k] = maxf(top[k], gv3.horizontal_speed())
		Input.action_release(IN.MOVE_FORWARD)
		Input.action_release(IN.SPRINT)
		await _frames(5)
	gv3.camera_rig.pitch = 0.0
	gv3.complete_transform(MechaController.Mode.ROBOT)
	_check("Caza: nivelado mantiene altura, trepa hacia la mira, recoge antes del suelo y Shift corre más",
		level < 1.5 and climbed > 6.0 and low > 1.0 and top[1] > top[0] * 1.25,
		"nivel ±%.1f m · trepó %.1f m · mínimo %.1f m · %.0f → %.0f m/s" % [level, climbed, low, top[0], top[1]])
	await _reset_gv3()

func _test_drone_and_guard() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 60.0))
	gv3.invulnerable_time = 999.0
	var fwd: Vector3 = -gv3.global_basis.z
	var drones: Array[Zombie] = []
	for i: int in 5:
		drones.append(await _spawn_zombie("drone", gv3.global_position + fwd * 30.0 + Vector3(i * 6.0 - 12.0, 0.0, 0.0)))
	for d: Zombie in drones:
		d.health = 5000.0
		d._attack_cd = 0.2
	var aloft: bool = true
	var most: int = 0
	var shots: int = 0
	for i: int in 240:
		await _frames(1)
		most = maxi(most, DroneZombie._shooters)
		shots = maxi(shots, get_tree().get_nodes_in_group(&"enemy_projectiles").size())
		if i > 60:
			for d: Zombie in drones:
				if d.global_position.y < 3.0:
					aloft = false
	for d: Zombie in drones:
		d.deactivate()
	var freed: bool = DroneZombie._shooters == 0
	for d: Zombie in drones:
		d.queue_free()
	var g: Zombie = await _spawn_zombie("guard", gv3.global_position + fwd * 40.0)
	g.process_mode = Node.PROCESS_MODE_DISABLED
	var gf: Vector3 = -g.global_basis.z
	var hp0: float = g.health
	g.take_damage(50.0, g.get_aim_point(), Vector3.ZERO, false, g.global_position + gf * 20.0)
	var front: float = hp0 - g.health
	hp0 = g.health
	g.take_damage(50.0, g.get_aim_point(), Vector3.ZERO, false, g.global_position - gf * 20.0)
	var back: float = hp0 - g.health
	g.take_damage(200.0, g.get_aim_point(), Vector3.ZERO, true, g.global_position + gf * 20.0, 2.0)
	var opened: bool = g.plates <= 0.0
	g.queue_free()
	var w3: bool = not (load("res://data/waves/wave_03.tres") as WaveData).mix.has(&"drone")
	var w5: Dictionary = (load("res://data/waves/wave_05.tres") as WaveData).mix
	var ramp: bool = WaveDirector.skill_for(2) == 0.0 and WaveDirector.skill_for(8) > 0.4 and WaveDirector.skill_for(40) == 1.0
	gv3.invulnerable_time = 0.0
	_check("Enemigos: las Avispas vuelan y como mucho 3 disparan a la vez; el Escudero solo cae por la espalda o con golpes pesados; dificultad por oleada",
		aloft and shots > 0 and most > 0 and most <= DroneZombie.MAX_SHOOTERS and freed and front < 3.0 and back >= 50.0 and opened and w3 and w5.has(&"drone") and w5.has(&"guard") and ramp,
		"en vuelo %s · disparos %d · a la vez %d · libera %s · frente %.1f · espalda %.1f · abierto %s · oleadas %s/%s · curva %s" % [
			aloft, shots, most, freed, front, back, opened, w3, w5.keys(), ramp])

# =====================================================================
# E11 · Peso, cabinas por forma y cifras
# =====================================================================
## Ningún golpe manda a un zombi a volar: ni el lanzador, ni explosiones por debajo, ni una ráfaga.
func _test_e11_nobody_flies() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var tops: Dictionary = {}
	for r: Array in [["runner", "lanzador"], ["runner", "explosion"], ["runner", "rafaga"], ["guard", "lanzador"], ["brute", "lanzador"]]:
		var z: Zombie = await _spawn_zombie(r[0], Vector3(-80.0, 0.0, 60.0))
		z.health = 50000.0
		z.data = z.data.duplicate()
		z.data.break_gauge = 1e6
		await _frames(4)
		var y0: float = z.global_position.y
		var top: float = 0.0
		for f: int in 70:
			if f == 0 and r[1] == "lanzador":
				z.take_damage(10.0, z.get_aim_point(), Vector3(0.0, 19.0, 0.0), true, gv3.global_position, 2.0, 0.0)
			elif f % 10 == 0 and r[1] == "explosion":
				z.take_damage(10.0, z.get_aim_point(), Vector3(3.0, 32.0, 0.0), true, gv3.global_position, 1.0, 0.0)
			elif f % 5 == 0 and r[1] == "rafaga":
				z.take_damage(5.0, z.get_aim_point(), Vector3(0.0, 1.0, -1.0), false, gv3.global_position, 1.0, 0.0)
			await _frames(1)
			top = maxf(top, z.global_position.y - y0)
		tops["%s/%s" % r] = snappedf(top, 0.1)
		z.queue_free()
		await _frames(2)
	_check("Peso: el lanzador levanta al Enjambre hasta 3 m, nada lo pasa de ahí y Escudero y Blindado no despegan",
		float(tops["runner/lanzador"]) > 2.0 and float(tops["runner/lanzador"]) < 3.4 and float(tops["runner/explosion"]) < 3.6
			and float(tops["runner/rafaga"]) < 0.5 and float(tops["guard/lanzador"]) < 0.4 and float(tops["brute/lanzador"]) < 0.4, str(tops))

## El salto del Enjambre es rasante y no persigue a quien vuela.
func _test_e11_leap_low() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	gv3.invulnerable_time = 60.0
	var z: Zombie = await _spawn_zombie("runner", Vector3(-80.0, 0.0, 78.0))
	z.health = 50000.0
	var top: float = 0.0
	var leapt: bool = false
	z._leap_cd = 0.0
	for f: int in 90:
		await _frames(1)
		leapt = leapt or z.state == Zombie.Z.LEAP
		top = maxf(top, z.global_position.y)
	z.queue_free()
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	gv3.complete_transform(MechaController.Mode.JET)
	gv3.set_physics_process(false)
	gv3.global_position = Vector3(-80.0, 22.0, 90.0)
	var z2: Zombie = await _spawn_zombie("runner", Vector3(-80.0, 0.0, 78.0))
	z2._leap_cd = 0.0
	var top2: float = 0.0
	var leapt2: bool = false
	for f: int in 90:
		await _frames(1)
		leapt2 = leapt2 or z2.state == Zombie.Z.LEAP
		top2 = maxf(top2, z2.global_position.y)
	z2.queue_free()
	gv3.set_physics_process(true)
	gv3.complete_transform(MechaController.Mode.ROBOT)
	_check("Peso: el Enjambre salta como máximo 2 m y no salta hacia un mecha que vuela",
		leapt and top < 2.4 and not leapt2 and top2 < 1.0,
		"saltó %s (%.1f m) · con el caza a 22 m: saltó %s (%.1f m)" % [leapt, top, leapt2, top2])

## El pie aplasta a los chicos y no a los grandes; un coloso arranca y gira más lento que un ágil.
func _test_e11_crush_and_turn() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var small: Zombie = await _spawn_zombie("runner", Vector3(-80.0, 0.0, 92.5))
	var big: Zombie = await _spawn_zombie("brute", Vector3(-83.0, 0.0, 95.0))
	small.health = 5000.0
	var hp := Vector2(small.health, big.health)
	gv3._slam(20.0)
	var hurt: bool = small.health < hp.x and is_equal_approx(big.health, hp.y)
	small.queue_free()
	big.queue_free()
	var acc: Dictionary = {}
	var turn: Dictionary = {}
	for id: String in ["sr5", "titan01"]:
		gv3.apply_chassis(_chassis(id))
		acc[id] = gv3.walk_accel()
		gv3.velocity = Vector3.ZERO
		gv3.facing_yaw = 0.0
		gv3.camera_rig.yaw = PI * 0.9
		gv3.aim_hold_time = 5.0
		for i: int in 15:
			gv3._update_facing(1.0 / 60.0)
		turn[id] = absf(angle_difference(0.0, gv3.facing_yaw))
	gv3.apply_chassis(_chassis("gv3"))
	gv3.aim_hold_time = 0.0
	_check("Peso: caer a plomo aplasta a los chicos (no al Blindado) y el TITÁN-01 arranca y gira más lento que el SR-5",
		hurt and float(acc.sr5) > float(acc.titan01) * 2.0 and float(turn.sr5) > float(turn.titan01) * 1.3 and float(turn.titan01) > 0.4,
		"aplasta %s · arranque %s · giro en 0,25 s %s" % [hurt, acc, turn])

## Caer sobre la horda: llega al suelo, no sale despedido, los aparta y vuelve a chocar con ellos.
func _test_e11_land_on_horde() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var zs: Array[Zombie] = []
	for i: int in 5:
		var z: Zombie = await _spawn_zombie("runner" if i < 4 else "brute", Vector3(-83.0 + 1.6 * i, 0.0, 94.5))
		z.health = 50000.0
		zs.append(z)
	gv3.collision_mask |= CollisionLayers.ENEMIES   # otras pruebas la guardan y restauran en pleno salto
	gv3.global_position.y = 13.0
	gv3.velocity = Vector3.ZERO
	var top: float = 0.0
	for f: int in 150:
		await _frames(1)
		top = maxf(top, gv3.horizontal_speed())
	var y: float = gv3.global_position.y
	var solid: bool = (gv3.collision_mask & CollisionLayers.ENEMIES) != 0
	for z: Zombie in zs:
		z.queue_free()
	_check("Peso: al caer sobre la horda el robot llega al suelo, no sale despedido y vuelve a chocar con ella",
		y < 0.3 and top < 6.0 and solid, "altura %.2f m · velocidad lateral máx. %.1f m/s · choca %s" % [y, top, solid])

func _test_e11_cockpit_kinds() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 60.0))
	var ck: CockpitView = gv3.camera_rig.cockpit
	Settings.first_person = true
	var K := CockpitView.Kind
	var got: Array = []
	var meshes: Dictionary = {}
	for r: Array in [["gv3", 0, K.ROBOT], ["gv3", 1, K.JET], ["kage_pyro", 1, K.JET], ["sr5", 1, K.BIKE], ["titan_v", 1, K.TANK], ["titan01", 1, K.TANK],
			["m9_valkyr", 1, K.JEEP], ["m9_valkyr", 2, K.HELI]]:
		gv3.apply_chassis(_chassis(r[0]))
		gv3.complete_transform([MechaController.Mode.ROBOT, MechaController.Mode.JET, MechaController.Mode.GUARDIAN][r[1]])
		for i: int in 40:
			await get_tree().process_frame
		await _seconds(0.45)
		meshes[ck._mesh.mesh] = true
		got.append(ck.kind == r[2] and ck.visible and ck._parts.size() == CockpitMesh.parts(r[2]).size())
	# En la moto, girar inclina la vista; con el balanceo a 0 no.
	gv3.apply_chassis(_chassis("sr5"))
	gv3.complete_transform(MechaController.Mode.JET)
	await _seconds(0.3)
	var lean: Array[float] = []
	var bob: float = Settings.cockpit_bob
	for b: float in [1.0, 0.0]:
		Settings.cockpit_bob = b
		gv3.velocity = Vector3(0.0, 0.0, -40.0)
		for i: int in 40:
			gv3.camera_rig.yaw += 0.03
			gv3.velocity = Vector3(-sin(gv3.camera_rig.yaw), 0.0, -cos(gv3.camera_rig.yaw)) * 40.0
			ck._update_feel(1.0 / 60.0)
		lean.append(absf(ck.view_roll))
	Settings.cockpit_bob = bob
	Settings.first_person = false
	gv3.apply_chassis(_chassis("gv3"))
	gv3.complete_transform(MechaController.Mode.ROBOT)
	await _seconds(0.6)
	_check("Cabina: seis interiores distintos según la forma; la moto se inclina en la curva y con balanceo 0 no",
		not got.has(false) and meshes.size() == 6 and lean[0] > 0.15 and lean[1] < 0.02,
		"formas %s · mallas %d · inclinación %.2f / %.2f rad" % [got, meshes.size(), lean[0], lean[1]])

func _test_e11_figures() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var rows: Array = HangarScreen.stat_rows(_chassis("gv3"))
	var bad: Array = []
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]:
		for r: Array in HangarScreen.stat_rows(_chassis(id)):
			if String(r[2]).begins_with("0 ") or String(r[2]) == "" or float(r[1]) <= 0.0:
				bad.append("%s %s" % [id, r[0]])
	var gun: float = HangarScreen.gun_dps(_chassis("gv3"))
	var real: float = gv3.get_node("WeaponSystem").primary_damage * gv3.get_node("WeaponSystem").primary_rate_robot * gv3.chassis.gun_affinity
	var hud: HUD = main.get_node("HUD") as HUD
	var ca: AbilityCallout = hud.callout
	ca.show_ability("Barrena", &"m_drill")
	GameFeelManager.report_hit(gv3.global_position, 1200.0, false, false)
	GameFeelManager.report_hit(gv3.global_position, 50.0, false, false)
	GameFeelManager.report_hit(gv3.global_position, 99.0, false, true)
	var live: bool = ca.is_showing() and ca.title == "BARRENA" and is_equal_approx(ca.damage, 1250.0) and ca.hits == 2
	_check("Cifras: el hangar da km/h, PV y daño/s reales de los 7 robots y el rótulo suma el daño de la habilidad",
		bad.is_empty() and rows.size() == 6 and is_equal_approx(gun, real) and live and AbilityCallout.thousands(1234567.0) == "1 234 567",
		"vacías %s · ráfaga %.0f/%.0f · rótulo %s (%.0f, %d)" % [bad, gun, real, ca.title, ca.damage, ca.hits])

func _e18_fire(heavy: bool, seconds: float) -> Dictionary:
	var rig: CameraRig = gv3.camera_rig
	var ws := gv3.get_node("WeaponSystem") as WeaponSystem
	ws.heat = 0.0
	ws._secondary_cd = 0.0
	var got: Dictionary = {"shots": 0, "kick": 0.0, "sway": 0.0, "flash": 0.0, "aim": 0.0}
	var cb := func(_n: Node3D, _d: Vector3, _h: bool, _c: Color, _s: bool) -> void: got.shots += 1
	ws.muzzle_fired.connect(cb)
	var act: StringName = IN.FIRE_SECONDARY if heavy else IN.FIRE_PRIMARY
	Input.action_press(act)
	var until: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		got.kick = maxf(got.kick, rig._gun.length())
		got.sway = maxf(got.sway, rig.cockpit._sway.length())
		got.flash = maxf(got.flash, rig.cockpit.flash)
		got.aim = maxf(got.aim, rig.get_aim_direction().angle_to(-rig.pitch_node.global_basis.z))
	Input.action_release(act)
	ws.muzzle_fired.disconnect(cb)
	return got

func _e18_view(inside: bool) -> void:
	Settings.first_person = inside
	await _seconds(0.9)

## Cada tiro sacude cámara y cuerpo en las dos vistas, sin mover la mira; en cabina, además,
## se ilumina el tablero y cruzan casquillos.
func _test_e18_shot_both_views() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 60.0))
	var rig: CameraRig = gv3.camera_rig
	var ck: CockpitView = rig.cockpit
	await _e18_view(false)
	var shells: int = ck.shells_made
	var out_l: Dictionary = await _e18_fire(false, 0.9)
	var out_h: Dictionary = await _e18_fire(true, 0.7)
	var none_out: bool = ck.shells_made == shells and out_l.flash == 0.0 and out_h.flash == 0.0
	await _e18_view(true)
	var in_l: Dictionary = await _e18_fire(false, 0.9)
	var cast: int = ck.shells_made - shells
	var in_h: Dictionary = await _e18_fire(true, 0.7)
	await _seconds(0.7)
	var rest: bool = rig._gun.length() < 0.001 and ck.flash < 0.05 and absf(gv3._pose._twist) < 0.03
	Settings.first_person = false
	await _seconds(0.8)
	var kicks: bool = out_l.kick > 0.0005 and in_l.kick > 0.0003 and out_h.kick > out_l.kick * 2.0 and in_h.kick > in_l.kick * 2.0 and out_h.kick < deg_to_rad(2.5)
	_check("Vistas: cada tiro patea la cámara en cabina y en tercera persona sin mover la mira; en cabina ilumina el tablero y cruzan casquillos",
		out_l.shots >= 4 and in_l.shots >= 4 and out_h.shots >= 1 and in_h.shots >= 1 and kicks and none_out and cast >= 4 and in_l.flash > 0.2 and in_h.flash > 0.5
			and in_h.sway > 0.01 and maxf(out_h.aim, in_h.aim) < 0.01 and rest,
		"tiros %d/%d %d/%d · patada %.4f/%.4f · %.4f/%.4f rad · casquillos %d · luz %.2f/%.2f · vaivén %.3f · mira %.4f · reposo %s" % [out_l.shots, in_l.shots, out_h.shots, in_h.shots,
			out_l.kick, out_h.kick, in_l.kick, in_h.kick, cast, in_l.flash, in_h.flash, in_h.sway, in_h.aim, rest])

## Al cruzar el casco el robot no se dibuja; dentro, el pecho tampoco pero las armas sí; al salir
## todo vuelve a su sitio (capas y hombros) y la cámara se abre de más un momento.
func _test_e18_view_change() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 60.0))
	var rig: CameraRig = gv3.camera_rig
	var ck: CockpitView = rig.cockpit
	await _e18_view(false)
	var bad: Array = []
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]:
		gv3.apply_chassis(_chassis(id))
		await _seconds(0.3)
		var rest: Vector3 = gv3.get_pivot(&"Shoulder_R").position
		var veiled: bool = false
		Settings.first_person = true
		for i: int in 200:
			await get_tree().process_frame
			veiled = veiled or (ck._veiled and not rig.camera.get_cull_mask_value(19))
			if ck.visible:
				break
		await _seconds(0.5)
		var ws := gv3.get_node("WeaponSystem") as WeaponSystem
		var arms: int = 0
		for n: Node in gv3.get_pivot(&"Shoulder_R").find_children("*", "MeshInstance3D", true, false):
			if (n as MeshInstance3D).layers != CockpitView.OWN_LAYER:
				arms += 1
		var raised: bool = gv3.get_pivot(&"Shoulder_R").position.y > rest.y + 0.05
		Settings.first_person = false
		var wide: float = 0.0
		for i: int in 400:
			await get_tree().process_frame
			wide = maxf(wide, rig._desired_len)
			if rig._fp <= 0.0 and rig._reveal <= 0.0:
				break
		await _seconds(0.3)
		var back: bool = gv3.get_pivot(&"Shoulder_R").position.distance_to(rest) < 0.01 and ck._hidden.is_empty() and not ck.visible \
			and rig.camera.get_cull_mask_value(19) and not CombatFX.inside
		if not (veiled and arms > 0 and raised and back and wide > rig._desired_len + 0.5 and ws != null):
			bad.append("%s velo %s brazos %d alto %s vuelve %s abre %.1f/%.1f" % [id, veiled, arms, raised, back, wide, rig._desired_len])
	gv3.apply_chassis(_chassis("gv3"))
	await _seconds(0.3)
	_check("Vistas: al entrar y salir de la cabina el casco no se ve por dentro, las armas quedan a la vista y todo se restaura en los 7 robots",
		bad.is_empty(), "con problemas: %s" % [bad])

## Balanceo en 0: ni el tablero ni la vista se mueven con disparos o pisadas.
func _test_e18_no_sickness() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 60.0))
	var bob: float = Settings.cockpit_bob
	await _e18_view(true)
	Settings.cockpit_bob = 0.0
	await _seconds(0.6)
	var ck: CockpitView = gv3.camera_rig.cockpit
	gv3.camera_rig.footstep(true, 1.5)
	var h: Dictionary = await _e18_fire(true, 0.7)
	var still: bool = h.kick < 0.0002 and h.sway < 0.002 and h.flash > 0.5
	Settings.cockpit_bob = bob
	Settings.first_person = false
	await _seconds(0.8)
	_check("Vistas: con el balanceo en 0 los disparos y pisadas no mueven la cabina ni la vista",
		still and not ck.visible, "patada %.4f · vaivén %.4f · luz %.2f" % [h.kick, h.sway, h.flash])

func _test_cockpit_view() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 60.0))
	var rig: CameraRig = gv3.camera_rig
	var out_d: float = rig.camera.global_position.distance_to(gv3.global_position + Vector3.UP * 6.0)
	await _tap(IN.VIEW)
	for i: int in 60:
		await get_tree().process_frame
	await _seconds(0.6)
	var ck: CockpitView = rig.cockpit
	var in_d: float = rig.camera.global_position.distance_to(gv3.global_position + Vector3.UP * 6.0)
	var inside: bool = Settings.first_person and rig.fp_blend() > 0.95 and ck.visible and in_d < 3.5 and out_d > 7.0
	var hides: bool = not ck._hidden.is_empty() and not rig.camera.get_cull_mask_value(19)
	# Apunta igual que en tercera persona.
	var aim_ok: bool = rig.get_aim_direction().angle_to(-rig.pitch_node.global_basis.z) < 0.01
	var all: bool = true
	for id: String in ["sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]:
		gv3.apply_chassis(_chassis(id))
		await _seconds(0.2)
		all = all and ck.visible and not ck._hidden.is_empty()
	gv3.apply_chassis(_chassis("gv3"))
	await _tap(IN.VIEW)
	for i: int in 60:
		await get_tree().process_frame
	await _seconds(0.6)
	var restored: bool = not Settings.first_person and not ck.visible and ck._hidden.is_empty() and rig.camera.get_cull_mask_value(19) \
		and rig.camera.global_position.distance_to(gv3.global_position + Vector3.UP * 6.0) > 7.0
	_check("Cabina: B entra y sale; el ojo va en la cabeza, oculta lo propio en los 7 robots y al salir se restaura",
		inside and hides and aim_ok and all and restored,
		"fuera %.1f m · dentro %.1f m · oculta %s · mira %s · robots %s · restaurada %s" % [out_d, in_d, hides, aim_ok, all, restored])


# =====================================================================
# Nivel 1: final, progreso, tutorial y medición
# =====================================================================
const LEVEL_TEST_PATH: String = "user://test_levels.cfg"

func _level_setup() -> WaveDirector:
	await _reset_gv3()
	LevelProgress.path = LEVEL_TEST_PATH
	DirAccess.remove_absolute(LEVEL_TEST_PATH)
	var hud := main.get_node("HUD") as HUD
	if hud.is_picker_open():
		hud._close_picker()
	hud.result.close()
	var d := main.get_node("WaveDirector") as WaveDirector
	_drop_freed(d)
	return d

func _level_teardown(d: WaveDirector) -> void:
	d.start()
	d.phase = WaveDirector.Phase.IDLE
	(main.get_node("HUD") as HUD)._close_picker()
	(gv3.get_node("Upgrades") as UpgradeManager).set_levels({})
	DirAccess.remove_absolute(LEVEL_TEST_PATH)
	LevelProgress.path = WaveDirector.SAVE_PATH
	_park_enemies()

## La oleada 4 sigue, la 5 gana: resultado con marca, sin cartas; seguir = Supervivencia
## con cartas; repetir = desde cero; en Supervivencia la 5 no termina nada.
func _test_level_victory() -> void:
	var d: WaveDirector = await _level_setup()
	var hud := main.get_node("HUD") as HUD
	var up := gv3.get_node("Upgrades") as UpgradeManager
	var l1: LevelData = LevelData.by_number(1)
	var data_ok: bool = l1 != null and l1.last_wave == 5 and l1.tutorial and l1.budget_for(1, 10) == 10 and l1.budget_for(3, 20) > 26 and l1.budget_for(9, 20) == 20 and LevelData.by_number(0) == null and LevelData.by_number(99) == null
	var wins: Array = []
	var cb := func(l: LevelData) -> void: wins.append(l.number)
	d.level_completed.connect(cb)
	d.start(l1)
	d.wave = 4
	d.combat_time = 200.0
	d._on_wave_cleared()
	var mid_ok: bool = d.phase == WaveDirector.Phase.INTERMISSION and wins.is_empty() and not d.pending_choices(0).is_empty()
	d._pending_picks.clear()
	hud._close_picker()
	d.wave = 5
	d.combat_time = 252.5
	d.score = 900
	d._on_wave_cleared()
	var run: Dictionary = RunSave.capture(d, gv3)
	await _seconds(HUD.RESULT_DELAY_S + 0.4)
	var won: bool = wins == [1] and d.phase == WaveDirector.Phase.VICTORY and d.pending_choices(0).is_empty() \
		and hud.is_result_open() and hud.is_picker_open() and LevelProgress.is_done(1) and is_equal_approx(LevelProgress.best_time(1), 252.5)
	var guard_ok: bool = hud.result._continue.disabled
	await _seconds(LevelResult.GUARD_S + 0.2)
	guard_ok = guard_ok and not hud.result._continue.disabled and hud.result._continue.has_focus()
	var waits: bool = d.wave == 5 and d.phase == WaveDirector.Phase.VICTORY
	hud.result._continue.pressed.emit()
	await _frames(3)
	var survival: bool = d.level == null and d.phase == WaveDirector.Phase.INTERMISSION and not hud.result.visible and not d.pending_choices(0).is_empty()
	# Repetir: peor tiempo no pisa la marca; mejoras y puntos vuelven a cero.
	d.start(l1)
	d.wave = 5
	d.combat_time = 300.0
	d.score = 50
	up.set_levels({up.catalog[0].id: 1})
	d._on_wave_cleared()
	await _seconds(HUD.RESULT_DELAY_S + 0.3)
	hud.result._repeat.pressed.emit()
	var again: bool = d.level == l1 and d.wave == 0 and d.score == 0 and is_zero_approx(d.combat_time) and up.levels.is_empty() \
		and not hud.result.visible and is_equal_approx(LevelProgress.best_time(1), 252.5)
	var better: bool = LevelProgress.record(1, 199.0) and not LevelProgress.record(1, 0.0) and is_equal_approx(LevelProgress.best_time(1), 199.0)
	d.start()
	d.wave = 5
	d._on_wave_cleared()
	var endless: bool = d.phase == WaveDirector.Phase.INTERMISSION and wins.size() == 2
	d.level_completed.disconnect(cb)
	_level_teardown(d)
	_check("Nivel 1: la oleada 5 termina en victoria con marca guardada; seguir pasa a Supervivencia, repetir empieza de cero y sin nivel no hay final",
		data_ok and mid_ok and won and int(run.level) == 0 and guard_ok and waits and survival and again and better and endless,
		"datos %s · oleada 4 sigue %s · gana %s · guardado sin nivel %s · botones %s · espera %s · seguir %s · repetir %s · marca %s · sin fin %s" % [
			data_ok, mid_ok, won, int(run.level) == 0, guard_ok, waits, survival, again, better, endless])

## El nivel y su tiempo se recuperan con CONTINUAR; un guardado viejo es Supervivencia.
func _test_level_resume_and_hangar() -> void:
	var d: WaveDirector = await _level_setup()
	var hud := main.get_node("HUD") as HUD
	var hs := _hs()
	d.start(LevelData.by_number(1))
	d.wave = 2
	d.combat_time = 61.0
	var run: Dictionary = JSON.parse_string(JSON.stringify(RunSave.capture(d, gv3)))
	d.start()
	RunSave.restore(run, d, gv3)
	var back: bool = d.level != null and d.level.number == 1 and d.wave == 2 and is_equal_approx(d.combat_time, 61.0)
	hs.open(hud._chassis_list, gv3.chassis, false, false)
	var first: bool = hs.chosen_level() == LevelData.by_number(1) and hs._mode_bar.visible
	hs.offer_run(run)
	var text_ok: bool = hs._continue_btn.text == "CONTINUAR · NIVEL 1 · OLEADA 3"
	hs._mode_buttons[1].pressed.emit()
	var surv: bool = hs.chosen_level() == null
	var bad: Array = []
	for s: Vector2 in [Vector2(2340, 1080), Vector2(1920, 1080), Vector2(1920, 1440)]:
		bad.append_array(hs.layout_problems(s))
		var r: Dictionary = hs.layout_for(s)
		var need: float = hs._rows[0].custom_minimum_size.y * hs._rows.size() + 8.0 * (hs._rows.size() - 1)
		if (r.modes as Rect2).intersects(r.list) or need > (r.list as Rect2).size.y + 1.0 or (r.privacy as Rect2).intersects(r.hint):
			bad.append([s, "modos"])
	hs.close(true)
	hs.open(hud._chassis_list, gv3.chassis, false, true)
	var hidden: bool = not hs._mode_bar.visible and hs.chosen_level() == null
	hs.close(true)
	run.erase("level")
	run.erase("time")
	RunSave.restore(run, d, gv3)
	var old: bool = d.level == null and d.wave == 2
	_level_teardown(d)
	_check("Nivel 1: el hangar ofrece Nivel 1 o Supervivencia sin solapes, y CONTINUAR recupera nivel y tiempo (guardados viejos = Supervivencia)",
		back and first and text_ok and surv and bad.is_empty() and hidden and old,
		"recupera %s · nivel 1 por defecto %s · texto %s · supervivencia %s · solapes %s · oculto entre oleadas %s · guardado viejo %s" % [back, first, text_ok, surv, bad, hidden, old])

func _test_level_tutorial() -> void:
	var d: WaveDirector = await _level_setup()
	var hud := main.get_node("HUD") as HUD
	var co: TutorialCoach = hud.coach
	var ends: Array = []
	var cb := func(n: int, s: bool) -> void: ends.append([n, s])
	co.finished.connect(cb)
	d.start(LevelData.by_number(1))
	hud._maybe_coach()
	await _frames(3)
	var shown: bool = co.active and co.visible and co.done.is_empty()
	await _press(IN.MOVE_FORWARD, 2.5)
	var moved: bool = co.done.has(&"move")
	await _press(IN.FIRE_PRIMARY, 0.3)
	var fired: bool = co.done.has(&"fire")
	await _press(IN.MELEE, 0.1)
	await _seconds(0.6)
	var slashed: bool = co.done.has(&"slash")
	gv3.complete_transform(MechaController.Mode.JET)
	await _frames(2)
	var formed: bool = co.done.size() == 4
	await _seconds(TutorialCoach.DONE_S + 0.3)
	var ended: bool = ends == [[4, false]] and not co.visible and LevelProgress.tutorial_seen()
	hud._maybe_coach()
	var once: bool = not co.active
	# Saltar con Enter, con un toque dentro del panel y al empezar la oleada 2.
	co.begin()
	await _frames(3)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ENTER
	ev.pressed = true
	co._unhandled_input(ev)
	co.begin()
	await _frames(3)
	var miss: bool = not co.try_touch(Vector2(5, 900))
	var hit: bool = co.try_touch(co.get_global_rect().get_center())
	co.begin()
	d.wave_started.emit(2)
	var skips: bool = ends.slice(1) == [[0, true], [0, true], [0, false]] and miss and hit and not co.active
	co.finished.disconnect(cb)
	gv3.complete_transform(MechaController.Mode.ROBOT)
	_level_teardown(d)
	_check("Tutorial: marca mover, disparar, espada y transformar, sale una sola vez y se salta con Enter, con un toque o al llegar la oleada 2",
		shown and moved and fired and slashed and formed and ended and once and skips,
		"sale %s · mover %s · disparar %s · espada %s · transformar %s · termina %s · una vez %s · saltar %s %s" % [shown, moved, fired, slashed, formed, ended, once, skips, ends])

## Qué se envía, qué no, y que apagarla corta el envío y olvida el número.
func _test_level_telemetry() -> void:
	var d: WaveDirector = await _level_setup()
	var was: bool = Settings.telemetry
	Settings.telemetry = true
	var path: String = "user://test_medicion.cfg"
	var a: String = Telemetry.player_id(path)
	var same: bool = a.length() == 36 and a[14] == "4" and Telemetry.player_id(path) == a
	Telemetry.forget(path)
	var changed: bool = Telemetry.player_id(path) != a
	Telemetry.forget(path)
	var t := Telemetry.new()
	add_child(t)
	var sent: Array = []
	t.sink = func(x: Dictionary) -> void: sent.append(x)
	t.bind(d, gv3)
	d.start(LevelData.by_number(1))
	d.wave_started.emit(1)
	gv3.died.emit()
	d.combat_time = 30.0
	d.wave_started.emit(1)   # reiniciar la oleada 1: la misma partida
	d.wave_started.emit(2)
	d.wave = 5
	d.level_completed.emit(d.level)
	d.start(LevelData.by_number(1))
	d.wave_started.emit(1)   # repetir el nivel: partida nueva
	var events: Array = sent.map(func(x: Dictionary) -> String: return "%s%d" % [x.p_evento, x.p_valor])
	var flow: bool = events == ["oleada1", "oleada1", "oleada2", "victoria5", "oleada1"] and sent[0].p_partida == sent[3].p_partida \
		and sent[4].p_partida != sent[0].p_partida and int(sent[2].p_caidas) == 1 and int(sent[0].p_nivel) == 1
	var keys: Array = (sent[0] as Dictionary).keys()
	keys.sort()
	var only: bool = keys == ["p_caidas", "p_canal", "p_chasis", "p_en_linea", "p_equipo", "p_evento", "p_jugador", "p_nivel", "p_partida", "p_segundos", "p_valor", "p_version"]
	Settings.telemetry = false
	d.wave_started.emit(3)
	var off: bool = sent.size() == 5
	var silent: bool = Telemetry.channel() == ""   # en pruebas nunca sale a la red
	Settings.telemetry = was
	t.queue_free()
	(main.get_node("HUD") as HUD).result.close()
	await _seconds(HUD.RESULT_DELAY_S + 0.2)
	_level_teardown(d)
	_check("Medición: envía oleada, victoria y repetición con un número al azar, solo esos datos, y apagarla corta el envío",
		same and changed and flow and only and off and silent,
		"número %s/%s · eventos %s %s · campos %s · apagada %s · sin red en pruebas %s" % [same, changed, flow, events, only, off, silent])

## Invitado en línea: ve la victoria del anfitrión y vuelve a la partida cuando este sigue.
func _test_level_online_guest() -> void:
	var d: WaveDirector = await _level_setup()
	var hud := main.get_node("HUD") as HUD
	var s: Dictionary = NetCodec.decode(NetCodec.encode({"phase": int(WaveDirector.Phase.VICTORY), "wave": 5, "level": 1}))
	var codec: bool = int(s.level) == 1 and int(s.phase) == int(WaveDirector.Phase.VICTORY)
	d.net_proxy = self
	d.net_apply(WaveDirector.Phase.CLEARING, 5, 10, 3, 0.0, 1, 1)
	d.net_apply(int(s.phase), 5, 700, 40, 0.0, 0, 1)
	await _seconds(HUD.RESULT_DELAY_S + 0.3)
	var seen: bool = d.level != null and hud.is_result_open() and not hud.result._continue.visible and not hud.result._repeat.visible \
		and LevelProgress.is_done(1) and is_zero_approx(LevelProgress.best_time(1))
	d.net_apply(WaveDirector.Phase.INTERMISSION, 5, 700, 40, 12.0, 0, 0)
	var back: bool = d.level == null and not hud.is_result_open()
	d.net_proxy = null
	_level_teardown(d)
	_check("Red: el invitado ve el nivel superado sin botones ni marca propia y sigue cuando el anfitrión continúa",
		codec and seen and back, "códec %s · resultado %s · sigue %s" % [codec, seen, back])

# =====================================================================
# E9 · Cada disparo sale por un cañón del diseño (auditoría completa: tools/audit_guns.tscn)
# =====================================================================
## Dispara 'act' con la cámara a 'yaw' grados del frente y devuelve [[origen, dirección, eje, boca visible]].
func _gun_shots(act: StringName, yaw: float, frames: int = 45) -> Array:
	var w := _weapons()
	var out: Array = []
	Projectile.net_hook = func(sh: Node, o: Vector3, d: Vector3, _s: float, _p: Dictionary) -> void:
		if sh != gv3:
			return
		var best: float = INF
		var axis := Vector3.ZERO
		var slot: String = ""
		for n: StringName in w._muzzles:
			var mz: Node3D = w._muzzles[n]
			if mz.is_visible_in_tree() and mz.global_position.distance_to(o) < best:
				best = mz.global_position.distance_to(o)
				axis = w.barrel_axis(mz)
				slot = n
		for i: int in 10:
			var tube: Array = w.launch_tube(i)
			if (tube[0] as Vector3).distance_to(o) < best:
				best = (tube[0] as Vector3).distance_to(o)
				axis = tube[1]
				slot = "tubo"
		out.append({"o": o, "d": d.normalized(), "gap": best, "off": rad_to_deg(axis.angle_to(d)), "slot": slot})
	w._secondary_cd = 0.0
	w._salvo_cd = 0.0
	if gv3.is_ground_vehicle():
		gv3.camera_rig.yaw = gv3.facing_yaw + deg_to_rad(yaw)
		await _frames(4)
	if act == IN.SALVO:
		await _tap(act)
	else:
		Input.action_press(act)
	for i: int in frames:
		w.heat = 0.0
		w.overheated = false
		gv3.velocity = Vector3.ZERO
		gv3.camera_rig.yaw = gv3.facing_yaw + deg_to_rad(yaw) if gv3.is_ground_vehicle() else gv3.camera_rig.yaw
		await _frames(1)
	Input.action_release(act)
	await _seconds(0.5)
	Projectile.net_hook = Callable()
	return out

func _gun_form(id: String, mode: MechaController.Mode) -> void:
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))
	gv3.apply_chassis(_chassis(id))
	_clear_build(gv3.get_node("Build") as BuildManager)
	gv3.complete_transform(mode)
	var hud := main.get_node("HUD") as HUD
	if hud.is_picker_open():
		hud._close_picker()   # con el selector abierto la tecla de salva elige carta
	await _seconds(0.5)

func _test_guns_by_design() -> void:
	var bad: PackedStringArray = []
	var n: int = 0
	for c: ChassisData in _all_chassis():
		for mode: int in [MechaController.Mode.ROBOT, MechaController.Mode.JET, MechaController.Mode.GUARDIAN]:
			if mode == MechaController.Mode.GUARDIAN and not c.guardian_mode:
				continue
			await _gun_form(String(c.id), mode as MechaController.Mode)
			for act: StringName in [IN.FIRE_PRIMARY, IN.FIRE_SECONDARY, IN.SALVO]:
				var shots: Array = await _gun_shots(act, 0.0)
				n += shots.size()
				var cone: float = 40.0 if act == IN.SALVO and c.salvo_kind == ChassisData.SalvoKind.SHURIKENS else 9.0
				if shots.is_empty():
					bad.append("%s/%d/%s no dispara" % [c.id, mode, act])
				for s: Dictionary in shots:
					if s.gap > 0.35 or s.off > cone:
						bad.append("%s/%d/%s a %.2f m y %.0f° del cañón" % [c.id, mode, act, s.gap, s.off])
						break
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	_check("E9: los 7 chasis, en todas sus formas, disparan ráfaga, cañón y salva desde un cañón o tubo visible y en su dirección",
		bad.is_empty() and n > 150, "%d disparos · %s" % [n, " · ".join(bad)])

func _test_guns_arc() -> void:
	# Cañones fijos (moto): con la mira a 90° disparan al tope de su giro, nunca de lado.
	await _gun_form("sr5", MechaController.Mode.JET)
	var fwd := -gv3.global_basis.z
	var bike: float = 0.0
	for s: Dictionary in await _gun_shots(IN.FIRE_PRIMARY, 90.0, 70):
		bike = maxf(bike, rad_to_deg(fwd.angle_to(s.d)))
	# Torreta del transporte: 360°. Mira atrás = dispara atrás.
	await _gun_form("titan_v", MechaController.Mode.JET)
	fwd = -gv3.global_basis.z
	var back: Array = await _gun_shots(IN.FIRE_PRIMARY, 170.0, 110)
	var apc: float = rad_to_deg(fwd.angle_to(back[-1].d)) if not back.is_empty() else 0.0
	# Acorazado: a la izquierda solo alcanza la torreta izquierda.
	await _gun_form("titan01", MechaController.Mode.JET)
	var only_left: bool = true
	var side: Array = await _gun_shots(IN.FIRE_PRIMARY, 90.0, 110)
	for s: Dictionary in side:
		only_left = only_left and String(s.slot).begins_with("JetMuzzle_L")
	# Jeep: el cañonazo sale de la artillería, no de la ametralladora.
	await _gun_form("m9_valkyr", MechaController.Mode.JET)
	var art: Array = await _gun_shots(IN.FIRE_SECONDARY, 40.0, 60)
	var art_ok: bool = art.size() == 1 and art[0].slot == "JetMuzzle_Cannon" and art[0].off < 9.0
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	_check("E9: cada soporte respeta sus topes (moto al frente, torreta del transporte 360°, torretas del acorazado por banda, artillería del jeep)",
		bike > 5.0 and bike < 40.0 and apc > 150.0 and side.size() > 2 and only_left and art_ok,
		"moto %.0f° · transporte %.0f° · acorazado %d tiros, solo banda %s · jeep %s" % [bike, apc, side.size(), only_left, art_ok])

func _test_guns_trigger() -> void:
	await _gun_form("gv3", MechaController.Mode.ROBOT)
	var w := _weapons()
	await _seconds(1.2)
	# Un toque con el brazo abajo: espera a que suba y sale UN tiro, ya apuntado.
	var tap: Array = await _gun_shots(IN.FIRE_PRIMARY, 0.0, 2)
	# Soltar tras una ráfaga no deja tiros de más.
	var count: Array[int] = [0]
	var cb := func(_h: bool) -> void: count[0] += 1
	Input.action_press(IN.FIRE_PRIMARY)
	await _seconds(0.6)
	Input.action_release(IN.FIRE_PRIMARY)
	await _frames(2)
	w.fired.connect(cb)
	await _seconds(0.6)
	w.fired.disconnect(cb)
	w.heat = 0.0
	_check("E9: el tiro espera a que el arma apunte (un toque = un disparo recto) y al soltar no salen disparos de más",
		tap.size() == 1 and tap[0].off < 9.0 and count[0] == 0,
		"toque %d tiros a %.1f° · de más %d" % [tap.size(), tap[0].off if not tap.is_empty() else -1.0, count[0]])

func _test_guns_abilities() -> void:
	# Full Burst: misiles por los lanzadores y rayo por el cañón, en los 7 chasis.
	var bad: PackedStringArray = []
	var e := _activate("Enemy_Static", Vector3(20.0, 0.0, 60.0))
	for c: ChassisData in _all_chassis():
		await _gun_form(String(c.id), MechaController.Mode.ROBOT)
		e.health = 9000.0
		gv3.burst = gv3.burst_max
		var shots: Array = []
		var w := _weapons()
		Projectile.net_hook = func(sh: Node, o: Vector3, _d: Vector3, _s: float, _p: Dictionary) -> void:
			if sh == gv3:
				var best: float = INF
				for i: int in 16:
					best = minf(best, (w.launch_tube(i)[0] as Vector3).distance_to(o))
				for n: StringName in w._muzzles:
					best = minf(best, (w._muzzles[n] as Node3D).global_position.distance_to(o))
				shots.append(best)
		gv3.state_machine.transition_to(&"FullBurst")
		await _seconds(2.5)
		Projectile.net_hook = Callable()
		if shots.size() < 20 or shots.max() > 0.35:
			bad.append("%s %d tiros, peor %.2f m" % [c.id, shots.size(), shots.max() if not shots.is_empty() else -1.0])
	_park(e)
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	_check("E9: el Full Burst sale de los lanzadores y del cañón, no de un punto en el aire", bad.is_empty(), " · ".join(bad))

# =====================================================================
# Propulsión: Shift en todas las formas y chorros que salen de sus toberas
# =====================================================================
## Metros recorridos en 1,5 s desde parado, con o sin Shift.
func _sprint_run(id: String, m: MechaController.Mode, sprint: bool) -> float:
	var mask: int = await _e6_start(id)
	gv3.complete_transform(m)
	var fly: bool = gv3.is_flying_form()
	if fly:
		gv3.global_position.y = 8.0
	gv3.state_machine.transition_to(&"Idle" if m == MechaController.Mode.ROBOT else (&"FlightMode" if fly else &"VehicleMode"))
	gv3.facing_yaw = 0.0
	gv3.velocity = Vector3.ZERO
	await _frames(5)
	var from: Vector3 = gv3.global_position
	Input.action_press(&"move_forward")
	if sprint:
		Input.action_press(&"sprint")
	await _frames(90)
	var d := gv3.global_position - from
	_release_all()
	gv3.collision_mask = mask
	return Vector2(d.x, d.z).length()

func _test_sprint_every_form() -> void:
	var bad: Array = []
	var out: Array[String] = []
	for c: Array in [["gv3", MechaController.Mode.ROBOT], ["gv3", MechaController.Mode.JET], ["gv3", MechaController.Mode.GUARDIAN],
			["m9_valkyr", MechaController.Mode.GUARDIAN], ["titan_v", MechaController.Mode.JET], ["titan01", MechaController.Mode.JET]]:
		var slow: float = await _sprint_run(c[0], c[1], false)
		var fast: float = await _sprint_run(c[0], c[1], true)
		out.append("%s/%d %.0f→%.0f m" % [c[0], c[1], slow, fast])
		if fast < slow * 1.25:
			bad.append(out[-1])
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	_check("Propulsión: Shift adelanta al menos un 25 % en 1,5 s en robot, caza, guardián, helicóptero y vehículos de tierra", bad.is_empty(), "%s · malos %s" % [out, bad])

## Los 7: el ancla de cada pie en su pie, dos chorros por pierna en su pantorrilla, y todos contra el avance.
func _test_jets_from_nozzles() -> void:
	var bad: Array = []
	for id: String in E4_CHASSIS:
		var mask: int = await _e6_start(id)
		for s: String in ["L", "R"]:
			var foot := gv3.visual.find_child("FootFX_" + s, true, false) as Node3D
			if foot.get_parent().name != "Ankle_" + s or absf(foot.position.x) > 0.1:
				bad.append([id, "pie " + s, foot.position])
			var jet := gv3.visual.find_child("LegJetFX_" + s, true, false) as Node3D
			if jet == null or jet.get_parent().name != "Knee_" + s or not jet.has_node("HeelJet/Core"):
				bad.append([id, "pierna " + s])
		Input.action_press(&"move_forward")
		Input.action_press(&"sprint")
		await _frames(70)
		var fwd: Vector3 = Vector3(gv3.velocity.x, 0.0, gv3.velocity.z).normalized()
		var lit: int = 0
		for f: Node3D in gv3._flames_robot + gv3._foot_jets:
			if not f.visible:
				continue
			lit += 1
			var gas: Vector3 = f.global_basis.y.normalized()
			if gas.dot(fwd) > -0.5 or gas.y > 0.3 or f.position.length() > 0.01:
				bad.append([id, f.get_parent().name, gas.snappedf(0.01)])
		if lit < 4:
			bad.append([id, "encendidos", lit])
		_release_all()
		gv3.collision_mask = mask
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3()
	_check("Propulsión: en los 7 mechas las llamas nacen en su tobera y empujan contra el avance, nunca hacia el cielo", bad.is_empty(), "malos %s" % [bad])

func _test_afterburner_feel() -> void:
	var mask: int = await _e6_start("gv3")
	await _reset_gv3(Vector3(20.0, 0.0, 100.0))   # pista larga
	Input.action_press(&"move_forward")
	await _frames(80)
	var b0: float = gv3.afterburn()
	var fov0: float = gv3.camera_rig.camera.fov
	Input.action_press(&"sprint")
	var b1: float = 0.0
	var fov1: float = 0.0
	for i: int in 60:
		await _frames(1)
		b1 = maxf(b1, gv3.afterburn())
		fov1 = maxf(fov1, gv3.camera_rig.camera.fov)
	_release_all()
	await _seconds(1.2)
	var off: float = gv3.afterburn()
	gv3.collision_mask = mask
	await _reset_gv3()
	_check("Propulsión: con Shift entra la postcombustión (llama, viento y campo de visión) y se apaga al soltar",
		b0 < 0.05 and b1 > 0.9 and off < 0.05 and fov1 > fov0 + 5.0, "postcombustión %.2f → %.2f → %.2f · FOV %.0f → %.0f" % [b0, b1, off, fov0, fov1])

# =====================================================================
# Derribo con levantada, aviso del salto, masa en los golpes y Avispa dentro de los muros
# =====================================================================
func _test_knockdown_and_rise() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	var out: Dictionary = {}
	for id: String in ["runner", "brute"]:
		var z: Zombie = await _spawn_zombie(id, Vector3(-80.0, 0.0, 60.0))
		z.health = 1e6
		z.plates = 0.0
		await _frames(5)
		var from: Vector3 = z.global_position
		z.take_damage(1.0, z.get_aim_point(), Vector3(0.0, 0.25, -1.0).normalized() * 34.0, true, from + Vector3(0.0, 0.0, 9.0), 2.0, 0.0)
		var lying: float = 0.0
		var straight: bool = false
		for f: int in 240:
			await _frames(1)
			lying = maxf(lying, z._lying)
			if f > 5 and z.state != Zombie.Z.AIRBORNE and z.state != Zombie.Z.STAGGER and z._lying == 0.0:
				straight = z._visual.basis.is_equal_approx(Basis.from_scale(Vector3.ONE * z._scale_var))
				break
		out[id] = [lying, straight]
		z.queue_free()
	_check("Derribo: el remate deja tendido al Enjambre, que se levanta derecho; el Blindado aguanta de pie",
		out.runner[0] > 0.95 and out.runner[1] and out.brute[0] == 0.0 and out.brute[1], str(out))

func _test_pounce_warns() -> void:
	await _reset_gv3(Vector3(-80.0, 0.0, 75.0))
	var z: Zombie = await _spawn_zombie("runner", Vector3(-80.0, 0.0, 60.0))
	z._leap_cd = 0.0
	var warned: int = 0
	var leapt: bool = false
	for f: int in 120:
		await _frames(1)
		if z.state == Zombie.Z.WINDUP and z._pounce:
			warned += 1
		elif z.state == Zombie.Z.LEAP:
			leapt = true
			break
	z.queue_free()
	_check("Salto del Enjambre: se agazapa al menos 0,2 s antes de saltar", leapt and warned >= 12, "aviso %d cuadros · salta %s" % [warned, leapt])

func _test_melee_heft() -> void:
	var h: Dictionary = {}
	for id: String in ["sr5", "gv3", "titan01"]:
		await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
		gv3.apply_chassis(_chassis(id))
		await _frames(3)
		h[id] = _melee().heft(0.45)
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("Peso en los golpes: SR-5 < GV-3 = 1 < TITÁN-01", h.sr5 < 1.0 and is_equal_approx(h.gv3, 1.0) and h.titan01 > 1.25, str(h))

func _test_drone_stays_inside() -> void:
	# Mismas distancias que con el muro viejo (±120 m), ahora contra el nuevo.
	var out: float = ArenaMap.HALF + 4.0
	var me := Vector3(out - 234.0, 0.0, -70.0)
	await _reset_gv3(me)
	var d: Zombie = await _spawn_zombie("drone", Vector3(out, -6.0, -59.0))   # donde se atascaba
	d.health = 1e6
	for f: int in 960:   # cruza el puerto por encima de los contenedores: hasta 16 s
		gv3.global_position = me
		await _frames(1)
		if f > 60 and d.global_position.distance_to(me) < 110.0:
			break
	var x: float = absf(d.global_position.x)
	var dist: float = d.global_position.distance_to(gv3.global_position)
	d.queue_free()
	_check("Avispa: no queda atascada fuera de los muros; vuelve y persigue al mecha", x <= DroneZombie.BOUND and dist < 117.0, "x %.0f · a %.0f m del mecha" % [x, dist])


# =====================================================================
# Mapa grande, misiones, Coloso por fases y progreso del piloto (27-12-2026)
# =====================================================================
const PILOT_TEST_PATH: String = "user://piloto_prueba.cfg"

## Todo lo que el juego necesita alcanzar está abierto y comunicado con el centro.
func _test_map_routes() -> void:
	var map := ArenaMap.find(get_tree())
	var bad: PackedStringArray = []
	var goal: Vector3 = Vector3(0.0, 0.0, 80.0)
	var spots: Dictionary = {"reactor": MissionDirector.REACTOR + Vector3(0.0, 0.0, 16.0)}
	for m: Node in _arena().get_node("Spawns/ZombieSpawns").get_children():
		spots[String(m.name)] = (m as Node3D).global_position
	for k: String in spots:
		var p: Vector3 = spots[k]
		var r: PackedVector3Array = map.route(p, goal)
		if absf(p.x) > ArenaMap.HALF or absf(p.z) > ArenaMap.HALF or r.is_empty() or r[-1].distance_to(goal) > 6.0:
			bad.append(k)
	var ring_bad: int = 0
	for i: int in 200:
		if not map.is_open(MissionTarget.ring_at(MissionTarget.ring_length() * i / 200.0)[0]):
			ring_bad += 1
	# La ronda es continua: a 1 m de avance, 1 m de distancia, y el rumbo sigue la marcha.
	var smooth: bool = true
	for i: int in int(MissionTarget.ring_length()):
		var a: Array = MissionTarget.ring_at(i)
		var b: Array = MissionTarget.ring_at(i + 1.0)
		var go: Vector3 = (b[0] as Vector3) - (a[0] as Vector3)
		var nose := Vector3(-sin(float(a[1])), 0.0, -cos(float(a[1])))
		smooth = smooth and absf(go.length() - 1.0) < 0.05 and go.normalized().dot(nose) > 0.98
	_check("Mapa: 480 m de lado, todas las apariciones y el reactor llegan al centro y la ronda del transporte está libre",
		bad.is_empty() and spots.size() >= 60 and ring_bad == 0 and smooth and is_equal_approx(ArenaMap.HALF, 240.0),
		"sin camino %s · puntos %d · ronda tapada %d · continua %s" % [bad, spots.size(), ring_bad, smooth])

## Romper abre el paso, los tanques estallan, el Coloso los aplasta y una partida nueva los repone.
func _test_map_breakables() -> void:
	var map := ArenaMap.find(get_tree())
	var tank: Breakable = null
	var box: Breakable = null
	for n: Node in get_tree().get_nodes_in_group(&"breakables"):
		var b := n as Breakable
		if b.blast > 0.0 and tank == null:
			tank = b
		elif b.blast <= 0.0 and box == null:
			box = b
	var closed: bool = not map.is_open(box.global_position)
	box.take_damage(box.max_health * 0.5)
	var holds: bool = not box.broken
	box.take_damage(box.max_health)
	await _frames(3)
	var opened: bool = box.broken and not box.visible and map.is_open(box.global_position) and (box.get_node("Shape") as CollisionShape3D).disabled
	var d := main.get_node("WaveDirector") as WaveDirector
	var z: Zombie = d._take_from_pool(&"brute")
	z.activate(tank.global_position + Vector3(9.0, 0.5, 0.0))
	var hp: float = z.health + z.plates
	await _frames(2)
	tank.take_damage(9999.0)
	await _frames(3)
	var burnt: bool = z.health + z.plates < hp
	z.deactivate()
	Breakable.restore_all(get_tree())
	await _frames(2)
	var back: bool = not box.broken and box.visible and not tank.broken and not map.is_open(box.global_position)
	var crushed: int = Breakable.smash(get_tree(), box.global_position, 4.0)
	Breakable.restore_all(get_tree())
	await _frames(2)
	_check("Mapa: las estructuras se rompen y abren el paso, los tanques queman a la horda, el Coloso las aplasta y vuelven en otra partida",
		closed and holds and opened and burnt and back and crushed >= 1,
		"tapa %s · aguanta %s · abre %s · quema %s · vuelve %s · aplasta %d" % [closed, holds, opened, burnt, back, crushed])

## Con un edificio en medio, el Blindado lo rodea en vez de empujar la pared.
func _test_enemy_goes_around() -> void:
	await _reset_gv3(Vector3(-40.0, 0.0, 128.0))
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	var d := main.get_node("WaveDirector") as WaveDirector
	var z: Zombie = d._take_from_pool(&"brute")
	z.activate(Vector3(-40.0, 0.5, 174.0))   # torre de 18 m entre los dos
	var t: float = 0.0
	var best: float = INF
	while t < 14.0 and best > 14.0:
		await _frames(6)
		t += 0.1
		best = minf(best, z.global_position.distance_to(gv3.global_position))
	z.deactivate()
	_park_enemies()
	_check("Mapa: un enemigo con un edificio delante lo rodea", best <= 14.0, "llegó a %.0f m en %.1f s" % [best, t])

## Las torres no atrapan a las Avispas: llegan aunque tengan un edificio de 34 m o una ruina delante.
func _test_drones_pass_towers() -> void:
	var far: PackedStringArray = []
	for c: Array in [[Vector3(-40.0, 14.0, 186.0), Vector3(-40.0, 0.0, 112.0)], [Vector3(64.0, 12.0, 222.0), Vector3(64.0, 0.0, 170.0)],
			[Vector3(132.0, 8.0, -52.0), Vector3(70.0, 0.0, -52.0)], [Vector3(-74.0, 20.0, -228.0), Vector3(-74.0, 0.0, -160.0)]]:
		await _reset_gv3(c[1])
		var d: Zombie = await _spawn_zombie("drone", c[0])
		d.health = 1e6
		var best: float = INF
		for f: int in 600:
			gv3.global_position = c[1]
			gv3.health = gv3.max_health
			await _frames(1)
			best = minf(best, d.global_position.distance_to(gv3.global_position))
			if best < 36.0:
				break
		if best >= 36.0:
			far.append("%s se quedó a %.0f m" % [c[0], best])
		d.queue_free()
	_check("Mapa: las Avispas rodean torres y ruinas hasta llegar al mecha", far.is_empty(), "%s" % [far])

func _test_strays_recalled() -> void:
	await _reset_gv3(Vector3(200.0, 0.0, 10.0))
	var d := main.get_node("WaveDirector") as WaveDirector
	var z: Zombie = d._take_from_pool(&"runner")
	z.activate(Vector3(-200.0, 0.5, 100.0))
	z.data = z.data.duplicate()
	z.data.move_speed = 0.0
	d._alive.append(z)
	for i: int in 8:
		d._recall_strays(0.3)
	var near: float = z.global_position.distance_to(gv3.global_position)
	d._alive.erase(z)
	z.queue_free()
	(d._pools[&"runner"] as Array).erase(z)
	_check("Mapa: quien quedó a más de 165 m y fuera de la vista reaparece cerca", near < 165.0, "a %.0f m" % near)

func _mission_setup() -> MissionDirector:
	_park_enemies()
	var d := main.get_node("WaveDirector") as WaveDirector
	d.start(LevelData.by_number(1))
	d.phase = WaveDirector.Phase.IDLE
	var m := MissionDirector.new()
	add_child(m)
	m.bind(d, gv3)
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	await _frames(1)
	return m

func _mission_teardown(m: MissionDirector) -> void:
	var d := main.get_node("WaveDirector") as WaveDirector
	m.stop()
	d.mission = null
	m.queue_free()
	for z: Zombie in d._alive.duplicate():
		z.deactivate()
	d._alive.clear()
	d.level = null
	d.phase = WaveDirector.Phase.IDLE
	_enemy("Enemy_Shooter").retire(false)
	_park_enemies()
	await _frames(2)

func _test_mission_defend() -> void:
	await _reset_gv3()
	var m: MissionDirector = await _mission_setup()
	var d := main.get_node("WaveDirector") as WaveDirector
	var ev: Array = []
	m.objective_done.connect(func(k: String) -> void: ev.append("ok " + k))
	m.objective_failed.connect(func(k: String) -> void: ev.append("falla " + k))
	d.wave = 1
	d._begin_wave()
	await _frames(90)
	var waits: bool = m.kind == "defend" and m.state == "travel" and d._alive.is_empty() and m.reactor != null
	gv3.global_position = MissionDirector.REACTOR + Vector3(0.0, 0.0, 45.0)
	await _frames(100)
	var fights: bool = m.state == "active" and not d._alive.is_empty()
	# Un Enjambre junto al reactor lo golpea; los disparos del jugador no lo dañan.
	gv3.global_position = Vector3(0.0, 0.0, 60.0)
	var z: Zombie = d._take_from_pool(&"runner")
	z.activate(MissionDirector.REACTOR + Vector3(12.0, 0.5, 0.0))
	d._alive.append(z)
	var full: float = m.reactor.health
	var t: float = 0.0
	while t < 8.0 and m.reactor.health >= full:
		await _frames(6)
		t += 0.1
	var bitten: bool = m.reactor.health < full
	m.reactor.take_damage(99999.0, m.reactor.global_position)
	await _frames(3)
	var lost: bool = ev.has("falla defend") and d.wave == 1 and d.phase == WaveDirector.Phase.INTERMISSION and m.retries == 1
	d._begin_wave()
	var tougher: bool = m.reactor.max_health > full
	m.state = "active"
	for a: Zombie in d._alive.duplicate():
		a.deactivate()
	d._alive.clear()
	d._budget = 0
	d.phase = WaveDirector.Phase.CLEARING
	await _frames(3)
	var won: bool = ev.has("ok defend") and d.wave == 2 and d.phase == WaveDirector.Phase.INTERMISSION
	(main.get_node("HUD") as HUD)._close_picker()
	d._pending_picks.clear()
	await _mission_teardown(m)
	_check("Misión 2: la horda espera a que llegues, ataca el reactor, perderlo repite la oleada con más aguante y limpiar la salva",
		waits and fights and bitten and lost and tougher and won,
		"espera %s · pelea %s · lo muerden %s · repite %s · aguanta más %s · gana %s" % [waits, fights, bitten, lost, tougher, won])

func _test_mission_chase() -> void:
	await _reset_gv3()
	var m: MissionDirector = await _mission_setup()
	var d := main.get_node("WaveDirector") as WaveDirector
	d.wave = 2
	d._begin_wave()
	await _frames(2)
	var t: MissionTarget = m.targets[0] if not m.targets.is_empty() else null
	var ok: bool = m.kind == "chase" and t != null and t.is_targetable() and EnemyRegistry.all(get_tree()).has(t)
	var p0: Vector3 = t.global_position
	await _seconds(2.0)
	var v: float = t.global_position.distance_to(p0) / 2.0
	var fast: bool = v > gv3.walk_speed and v < gv3.vehicle_speed
	# Sin enemigos la oleada no termina mientras el transporte siga vivo.
	for a: Zombie in d._alive.duplicate():
		a.deactivate()
	d._alive.clear()
	d._budget = 0
	d.phase = WaveDirector.Phase.CLEARING
	await _frames(20)
	var holds: bool = d.phase == WaveDirector.Phase.CLEARING and d.wave == 3
	t._t = MissionTarget.TIRE_S + 1.0
	var tire: bool = t.speed() < gv3.walk_speed
	t.take_damage(99999.0, t.get_aim_point(), Vector3.ZERO, true, gv3.global_position)
	await _frames(5)
	var won: bool = m.state == "done" and d.phase == WaveDirector.Phase.INTERMISSION
	(main.get_node("HUD") as HUD)._close_picker()
	d._pending_picks.clear()
	await _mission_teardown(m)
	_check("Misión 3: el transporte huye más rápido que un robot a pie y menos que un vehículo; la oleada no termina hasta destruirlo",
		ok and fast and holds and tire and won, "blanco %s · %.0f m/s %s · retiene %s · rueda %s · gana %s" % [ok, v, fast, holds, tire, won])

func _test_mission_beacons() -> void:
	await _reset_gv3()
	var m: MissionDirector = await _mission_setup()
	var d := main.get_node("WaveDirector") as WaveDirector
	d.wave = 3
	d._begin_wave()
	await _frames(2)
	var three: bool = m.kind == "beacons" and m.targets.size() == 3
	var stands: bool = true
	for t: MissionTarget in m.targets:   # cada una apoyada en una azotea o plataforma
		var q := PhysicsRayQueryParameters3D.create(t.global_position + Vector3.UP * 0.5, t.global_position + Vector3.DOWN * 1.0, CollisionLayers.SCENERY)
		stands = stands and not get_viewport().world_3d.direct_space_state.intersect_ray(q).is_empty()
	var b: MissionTarget = m.targets[0]
	b.take_damage(100.0, b.get_aim_point(), Vector3.ZERO, false, b.global_position + Vector3(60.0, 0.0, 0.0))
	var outside: float = b.max_health - b.health
	b.take_damage(100.0, b.get_aim_point(), Vector3.ZERO, false, b.global_position + Vector3(12.0, 0.0, 0.0))
	var inside: float = b.max_health - b.health - outside
	for t: MissionTarget in m.targets.duplicate():
		t.take_damage(99999.0, t.get_aim_point(), Vector3.ZERO, false, t.global_position)
	await _frames(3)
	var won: bool = m.state == "done" and m.targets.is_empty()
	# Pasado un rato la cúpula se agota: se rompen también de lejos.
	var late := MissionTarget.make(MissionTarget.Type.BEACON, 500.0)
	add_child(late)
	late._t = MissionTarget.DOME_S + 1.0
	late.take_damage(100.0, late.get_aim_point(), Vector3.ZERO, false, Vector3(80.0, 0.0, 0.0))
	won = won and is_equal_approx(late.health, 400.0)
	late.free()
	# Resistencia no lleva misiones: el TOP compara partidas iguales.
	d.start_endurance()
	m.begin_wave(3, null)
	won = won and m.kind == "" and m.targets.is_empty()
	d.endurance = false
	await _mission_teardown(m)
	_check("Misión 4: tres balizas en alto cuya cúpula frena lo que viene de fuera", three and stands and is_equal_approx(outside, 10.0) and is_equal_approx(inside, 100.0) and won,
		"tres %s · apoyadas %s · fuera %.0f · dentro %.0f · gana %s" % [three, stands, outside, inside, won])

## Mata a todos los vivos de la oleada, como si cayeran peleando.
func _clear_alive(d: WaveDirector) -> void:
	for a: Zombie in d._alive.duplicate():
		a.deactivate()
	d._alive.clear()

func _test_mission_sweep() -> void:
	await _reset_gv3()
	var m: MissionDirector = await _mission_setup()
	var d := main.get_node("WaveDirector") as WaveDirector
	d.wave = 0
	d._begin_wave()
	await _frames(60)
	var turret := _enemy("Enemy_Shooter")
	var quiet: bool = turret.retired and not turret.is_targetable() and not turret.can_process() and not EnemyRegistry.all(get_tree()).has(turret)
	var first: bool = quiet and m.kind == "sweep" and m.state == "active" and m.sector()[0] == "CENTRO" and not d._alive.is_empty()
	# El centro suelta solo su parte; al caer todos, toca el distrito y nadie aparece hasta llegar.
	for i: int in 40:
		_clear_alive(d)
		await _frames(6)
		if m.state == "travel":
			break
	var left: int = d.budget_left()
	await _frames(90)
	var waits: bool = m.state == "travel" and m.step == 1 and left > 0 and d.budget_left() == left and d._alive.is_empty() and m.markers().size() == 1
	var c: Vector3 = m.sector()[1]
	gv3.global_position = c + Vector3(-40.0, 0.0, 0.0)
	await _frames(20)
	var inside: bool = m.state == "active" and m.targets.size() == 1
	var worst: float = 0.0
	var close: float = INF
	for i: int in 60:
		var p: Vector3 = d._pick_spawn_point()
		worst = maxf(worst, p.distance_to(c))
		close = minf(close, p.distance_to(gv3.global_position))
	var placed: bool = worst <= float(m.sector()[2]) and close >= WaveDirector.AREA_GAP
	# El repetidor retiene la oleada; en el aire es un blanco fijable y con el tiempo baja.
	var r: MissionTarget = m.targets[0]
	var up: bool = r.global_position.y > 70.0 and r.is_targetable() and MissionTarget.relay_altitude(MissionTarget.RELAY_S + 20.0) < 35.0
	for i: int in 30:
		_clear_alive(d)
		d._budget = 0
		await _frames(3)
	var holds: bool = d.wave == 1 and d.phase != WaveDirector.Phase.INTERMISSION
	r.take_damage(99999.0, r.get_aim_point(), Vector3.ZERO, true, gv3.global_position)
	for i: int in 10:
		_clear_alive(d)
		d._budget = 0
		await _frames(3)
	var won: bool = m.state == "done" and d.phase == WaveDirector.Phase.INTERMISSION
	(main.get_node("HUD") as HUD)._close_picker()
	d._pending_picks.clear()
	# Quien no viaja no se queda solo: a los TRAVEL_MAX s la horda sale alrededor de él.
	await _reset_gv3()
	d.level = null
	d.wave = 5
	d._begin_wave()
	var three: bool = m.sectors.size() == 3 and m.state == "travel"
	m._t = MissionDirector.TRAVEL_MAX + 1.0
	await _frames(10)
	var late: bool = m.state == "active" and m.spawn_area().is_empty()
	# Resistencia: ni sectores ni techo nuevo.
	d.start_endurance()
	d._begin_wave()
	var same: bool = not turret.retired and turret.is_targetable() and m.kind == "" and is_equal_approx(ArenaMap.sky, 70.0)
	d.endurance = false
	d.start()
	same = same and is_equal_approx(ArenaMap.sky, 140.0)
	await _mission_teardown(m)
	_check("Misión 1: la oleada se reparte entre sectores, espera a que llegues, el repetidor aéreo la retiene y nadie se atasca; Resistencia no cambia",
		first and waits and inside and placed and up and holds and won and three and late and same,
		"centro %s · espera %s · llega %s · aparecen %s (%.0f m, %.0f m) · repetidor %s · retiene %s · gana %s · tres %s · tarde %s · resistencia %s" % [
			first, waits, inside, placed, worst, close, up, holds, won, three, late, same])

func _test_sky_and_walls() -> void:
	var top: Array[float] = []
	for sky: float in [ArenaMap.SKY_ENDURANCE, ArenaMap.SKY]:
		ArenaMap.sky = sky
		await _reset_gv3(Vector3(0.0, 0.0, 60.0))
		_clear_build(gv3.get_node("Build") as BuildManager)
		gv3.complete_transform(MechaController.Mode.JET)
		gv3.global_position = Vector3(0.0, 50.0, 60.0)
		gv3.state_machine.transition_to(&"FlightMode")
		gv3.camera_rig.yaw = 0.0
		var y: float = 0.0
		Input.action_press(IN.MOVE_FORWARD)
		for i: int in 420:
			gv3.camera_rig.pitch = deg_to_rad(60.0)
			gv3.global_position.x = 0.0
			gv3.global_position.z = 60.0
			await _frames(1)
			y = maxf(y, gv3.global_position.y)
		top.append(y)
		_release_all()
	# Por encima del muro choca con el borde del mapa y sigue volando.
	gv3.global_position = Vector3(210.0, 90.0, 0.0)
	gv3.camera_rig.yaw = -PI * 0.5
	gv3.camera_rig.pitch = 0.0
	Input.action_press(IN.MOVE_FORWARD)
	await _seconds(2.0)
	_release_all()
	var x: float = gv3.global_position.x
	var flies: bool = gv3.global_position.y > 60.0
	gv3.complete_transform(MechaController.Mode.ROBOT)
	await _reset_gv3()
	_check("Vuelo: techo de 140 m (70 en Resistencia) y por encima del muro no se sale del mapa",
		top[0] > 66.0 and top[0] < 115.0 and top[1] > 130.0 and top[1] < 146.0 and x > 225.0 and x < ArenaMap.HALF and flies,
		"70 → %.0f m · 140 → %.0f m · borde x %.0f · sigue en vuelo %s" % [top[0], top[1], x, flies])

func _test_far_city() -> void:
	var far := _arena().get_node_or_null("Decor/FarCity") as MeshInstance3D
	var ok: bool = far != null and far.mesh.get_surface_count() == 1 and far.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tris: int = 0
	var box := AABB()
	if ok:
		tris = (far.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		box = far.mesh.get_aabb()
	_check("Mapa: el fondo lejano es una sola llamada de dibujo, liviano y dentro de la vista de la cámara",
		ok and tris < 10000 and box.size.x > 1800.0 and box.size.x < 2400.0, "%d triángulos · %s" % [tris, box.size])

## El robot y un zombi se dibujan en pocas mallas, las piezas siguen mandando y se pueden soltar.
func _test_perf_rig() -> void:
	RigMesh.enabled = true
	var z: Zombie = await _spawn_zombie("runner", gv3.global_position + Vector3(0, 0, -20))
	await _frames(4)
	var one: bool = z._rig != null and z._rig.mesh.get_surface_count() == 1 and z._meshes.size() == 1
	var arm := z._pivots[&"Shoulder_L"] as Node3D
	var i: int = z._pieces.find(arm.get_node("Body"))
	var drawn: bool = z._rig._rows[i * 3] != Vector4.ZERO
	z.sever_arm(0)
	z._rig.sync()
	var cut: bool = z._rig._rows[i * 3] == Vector4.ZERO
	z._flash(true)
	var lit: bool = (z._rig.hulls[0].get_shader_parameter(&"flash") as Color).a > 0.1
	z.queue_free()
	gv3.apply_chassis(gv3.chassis)
	await _frames(2)
	var r: RigMesh = gv3._rigs[0]
	var few: bool = r.mesh.get_surface_count() <= 3 and r.pieces.size() >= 20 and gv3.hull_materials().has(r.hulls[0])
	gv3.set_rigs_dissolved(true)
	var loose: bool = not r.visible
	gv3.set_rigs_dissolved(false)
	RigMesh.enabled = false
	gv3.apply_chassis(gv3.chassis)
	await _frames(2)
	_check("Rendimiento: robot y zombi en una malla por material; un brazo arrancado desaparece, el destello va en el cuerpo y la cabina suelta las piezas",
		one and drawn and cut and lit and few and loose, "zombi %s · brazo %s→%s · destello %s · robot %s · cabina %s" % [one, drawn, cut, lit, few, loose])

## La arena fija se une por material; lo que se rompe queda suelto y nada desaparece del árbol.
func _test_perf_static() -> void:
	var a := (load("res://scenes/arena/Arena.tscn") as PackedScene).instantiate() as Node3D
	add_child(a)
	a.global_position = Vector3(0, -2000, 0)
	await get_tree().process_frame
	var n0: int = a.find_children("*", "MeshInstance3D", true, false).size()
	var joined: int = StaticBatch.apply(a)
	var batches: int = a.get_node("StaticBatch").get_child_count()
	var free: bool = true
	for b: Node in a.find_children("*", "Breakable", true, false):
		free = free and StaticBatch._scripted(b.get_child(0), a)
	var tris: int = 0
	for b: Node in a.get_node("StaticBatch").get_children():
		tris += (b as MeshInstance3D).mesh.get_faces().size() / 3
	var n1: int = a.find_children("*", "MeshInstance3D", true, false).size()
	a.queue_free()
	_check("Rendimiento: la arena fija pasa de más de 100 mallas a menos de 20 sin perder nodos ni lo que se rompe",
		joined > 100 and batches < 20 and free and tris > 20000 and n1 == n0 + batches, "%d mallas → %d · %d triángulos · rompibles sueltos %s" % [joined, batches, tris, free])

## Chispas y destellos: se escriben una vez en dos listas fijas, sin crear nodos por efecto.
func _test_perf_sparks() -> void:
	var fx := SparkFX.instance()
	var kids: int = fx.get_child_count()
	var made0: int = SparkFX.made
	for i: int in 100:
		var b := fx.burst(Vector3.ZERO, 12, 0.5, Color(1, 0.8, 0.4), 0.5, 4.0)
		b.direction = Vector3.UP
		fx.flash(Vector3.ZERO, 2.0, Color.WHITE, 0.1, false)
		fx._flush()
	var ok: bool = SparkFX.made - made0 == 1200 and fx.get_child_count() == kids and fx._sparks.instance_count == SparkFX.MAX_SPARKS
	_check("Rendimiento: 100 ráfagas de chispas y 100 destellos sin nodos nuevos", ok and kids == 2, "partículas %d · nodos %d" % [SparkFX.made - made0, fx.get_child_count()])
	fx.queue_free()

## El hangar apaga el mundo 3D; con la precarga dibujando no puede: sus shaders se compilarían en plena pelea.
func _test_perf_warmup() -> void:
	var was: bool = RigMesh.enabled
	var drew: bool = HordeWarmup.drawing
	var root := get_tree().root
	RigMesh.enabled = true
	HordeWarmup.drawing = true
	HangarScreen.rest_world(true)
	var on: bool = not root.disable_3d
	HordeWarmup.drawing = false
	HangarScreen.rest_world(true)
	var off: bool = root.disable_3d
	HangarScreen.rest_world(false)
	RigMesh.enabled = was
	HordeWarmup.drawing = drew
	_check("Rendimiento: el hangar no apaga el mundo mientras la precarga dibuja los efectos", on and off and not root.disable_3d, "precarga %s · hangar %s" % [on, off])

func _test_android_back() -> void:
	var pm := main.get_node("PauseMenu") as PauseMenu
	var tc := main.get_node("TouchControls") as TouchControls
	var was: bool = tc.enabled
	tc.enabled = true
	var k := InputEventKey.new()
	k.keycode = KEY_BACK
	k.pressed = true
	tc._input(k)
	var stays: bool = tc.enabled
	pm.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	for i: int in 4:
		await get_tree().process_frame
	var opens: bool = pm.is_open() and get_tree().paused
	pm.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	for i: int in 4:
		await get_tree().process_frame
	var closes: bool = not pm.is_open() and not get_tree().paused
	tc.enabled = was
	_check("Android: «atrás» pausa, otra vez vuelve al juego, y no esconde los controles táctiles", stays and opens and closes,
		"táctil %s · pausa %s · vuelve %s" % [stays, opens, closes])

func _spawn_test_boss(at: Vector3) -> BossZombie:
	var d := main.get_node("WaveDirector") as WaveDirector
	var b := d._take_from_pool(&"boss") as BossZombie
	b.toughness = 1.0
	b.activate(at)
	return b

func _test_boss_stages() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 60.0))
	_park_enemies()
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	var b := _spawn_test_boss(Vector3(0.0, 0.0, 20.0))
	var stages: Array = []
	b.phase_changed.connect(func(n: int) -> void: stages.append(n))
	await _frames(3)
	b.health = b.data.max_health * 0.6
	await _frames(3)
	var pools: int = get_tree().get_nodes_in_group(&"acid_pools").size()
	b.health = b.data.max_health * 0.3
	await _frames(3)
	var more: int = get_tree().get_nodes_in_group(&"acid_pools").size()
	# El charco avisa antes de quemar, y saltando no quema.
	b.process_mode = Node.PROCESS_MODE_DISABLED
	for n: Node in get_tree().get_nodes_in_group(&"acid_pools"):
		n.queue_free()
	await _frames(2)
	gv3.invulnerable_time = 0.0
	gv3.velocity = Vector3.ZERO
	gv3.global_position.y = 0.0
	var pool := AcidPool.spawn(b, gv3.global_position)
	var hp: float = gv3.health
	await _seconds(AcidPool.WARN - 0.3)
	var warned: bool = gv3.health >= hp
	await _seconds(1.2)
	var burns: bool = gv3.health < hp
	b.deactivate()
	b.process_mode = Node.PROCESS_MODE_DISABLED
	await _frames(3)
	var dries: bool = not is_instance_valid(pool)
	_check("Coloso: cambia de fase al 66 % y al 33 %, siembra charcos que avisan antes de quemar y se secan con él",
		stages == [2, 3] and pools == 5 and more == 13 and warned and burns and dries,
		"fases %s · charcos %d → %d · avisa %s · quema %s · se secan %s" % [stages, pools, more, warned, burns, dries])

func _test_boss_cinema() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 60.0))
	var hud := main.get_node("HUD") as HUD
	var c := BossCinema.new()
	hud.add_child(c)
	c.hud = hud
	var b := _spawn_test_boss(Vector3(0.0, 0.0, 10.0))
	c.play(b, "intro")
	await _frames(20)
	var shows: bool = c.visible and not hud.visible and c._cam.current and gv3.invulnerable_time > 2.0
	var key := InputEventKey.new()
	key.physical_keycode = KEY_SPACE
	key.pressed = true
	c._t = 1.0
	c._input(key)
	await _frames(2)
	var skipped: bool = hud.visible and not c.visible and gv3.camera_rig.camera.current
	c.play(b, "outro")
	await _frames(4)
	var slow: bool = Engine.time_scale < 0.5
	c._t = BossCinema.OUTRO_S
	await get_tree().process_frame
	await get_tree().process_frame
	var normal: bool = is_equal_approx(Engine.time_scale, 1.0) and hud.visible and gv3.camera_rig.camera.current
	b.deactivate()
	c.queue_free()
	Engine.time_scale = 1.0
	gv3.invulnerable_time = 0.0   # el cine lo protege varios segundos: no contagiar a las siguientes
	_park_enemies()
	_check("Coloso: la entrada oculta el HUD, protege al jugador y se salta; la caída va lenta y devuelve el tiempo y la cámara",
		shows and skipped and slow and normal, "entrada %s · salta %s · lenta %s · vuelve %s" % [shows, skipped, slow, normal])

func _pilot_begin() -> void:
	DirAccess.remove_absolute(PILOT_TEST_PATH)
	PilotProfile.path = PILOT_TEST_PATH

func _pilot_end() -> void:
	DirAccess.remove_absolute(PILOT_TEST_PATH)
	PilotProfile.path = PilotProfile.DEFAULT_PATH

func _test_pilot_profile() -> void:
	await _reset_gv3()
	_pilot_begin()
	var fresh: bool = PilotProfile.level() == 1 and PilotProfile.kit_slots() == 0 and PilotProfile.kit().is_empty()
	var cat: Array[PartData] = BuildManager.catalog()
	var first: bool = PilotProfile.discover(cat[0].id) and not PilotProfile.discover(cat[0].id)
	var locked: bool = PilotProfile.toggle_kit(String(cat[0].id)) != "" and PilotProfile.toggle_kit("no_existe") != ""
	var got: PackedStringArray = PilotProfile.gain(300)
	var up: bool = PilotProfile.level() == 2 and got.size() == 2 and PilotProfile.kit_slots() == 1
	var on: bool = PilotProfile.toggle_kit(String(cat[0].id)) == "" and PilotProfile.kit().size() == 1
	var other: PartData = null
	for p: PartData in cat:
		if p.slot != cat[0].slot:
			other = p
	PilotProfile.discover(other.id)
	var full: bool = PilotProfile.toggle_kit(String(other.id)).contains("nivel 4") and PilotProfile.kit().size() == 1
	var build := gv3.get_node("Build") as BuildManager
	_clear_build(build)
	var worn: bool = PilotProfile.equip_kit(build) == 1 and build.part_in(cat[0].slot) == cat[0]
	_clear_build(build)
	# Pintura: cambia los colores del recurso y "de fábrica" los devuelve exactos.
	var c: ChassisData = _chassis("gv3")
	var orig: Color = c.color_primary
	var denied: bool = not PilotProfile.set_paint(c, "oro") and c.color_primary == orig
	var painted: bool = PilotProfile.set_paint(c, "arena") and c.color_primary != orig
	var clean: bool = PilotProfile.set_paint(c, "") and c.color_primary == orig
	PilotProfile.gain(9999999)
	var top: Dictionary = PilotProfile.rank(PilotProfile.xp())
	var capped: bool = int(top.level) == PilotProfile.MAX_LEVEL and int(top.into) <= int(top.need) and PilotProfile.next_unlock().is_empty()
	_pilot_end()
	_check("Piloto: la experiencia abre espacios de kit y pinturas, las piezas quedan guardadas y el kit se equipa al empezar",
		fresh and first and locked and up and on and full and worn and denied and painted and clean and capped,
		"nuevo %s · descubre %s · cerrado %s · sube %s · kit %s · lleno %s · equipa %s · pintura %s/%s/%s · tope %s" % [
			fresh, first, locked, up, on, full, worn, denied, painted, clean, capped])

func _test_workshop() -> void:
	_pilot_begin()
	PilotProfile.gain(2000)
	PilotProfile.discover(BuildManager.catalog()[0].id)
	var hud := main.get_node("HUD") as HUD
	var hs: HangarScreen = hud.hangar_screen
	hs.open(hud._chassis_list, gv3.chassis, false, true)
	await _frames(2)
	var fits: bool = true
	for s: Vector2 in [Vector2(1920, 1080), Vector2(2340, 1080), Vector2(1440, 1080)]:
		fits = fits and hs.layout_problems(s).is_empty()
	hs._layout()
	hs._workshop_btn.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var w: WorkshopPanel = hs.workshop
	var opens: bool = w.visible and hs.covered and w._parts.get_child_count() == BuildManager.catalog().size() and w._paints.get_child_count() == PilotProfile.PAINTS.size()
	var screen := Rect2(Vector2.ZERO, w.size)
	var inside: bool = true
	for g: GridContainer in [w._parts, w._paints]:
		for b: Node in g.get_children():
			inside = inside and screen.encloses((b as Control).get_global_rect())
	(w._parts.get_child(0) as Button).pressed.emit()
	var kit: bool = PilotProfile.kit().size() == 1
	w._back.pressed.emit()
	var closes: bool = not w.visible and not hs.covered and hs.is_open()
	hs.close(true)
	_pilot_end()
	_check("Taller: cabe en el hangar en tres tamaños de pantalla, muestra piezas y pinturas y arma el kit",
		fits and opens and inside and kit and closes, "cabe %s · abre %s · dentro %s · kit %s · cierra %s" % [fits, opens, inside, kit, closes])

## En celular la voz del escuadrón no tapa "Primeros pasos" ni llega a la mira.
func _test_radio_below_coach() -> void:
	await _reset_gv3()
	var hud := main.get_node("HUD") as HUD
	_tc_on()
	var touch0: bool = hud._touch_layout_on
	hud._touch_layout_on = true
	var md := MissionDirector.new()
	var mh := MissionHUD.new()
	hud.add_child(mh)
	mh.bind(hud, md)
	var was: bool = hud.coach.active
	hud.coach.active = true
	hud.coach.visible = true
	# Medidas del celular: el panel va bajo el riel de botones (TutorialCoach._process).
	hud.coach.size = Vector2(TutorialCoach.W, TutorialCoach.TITLE_H + TutorialCoach.STEPS.size() * TutorialCoach.ROW + TutorialCoach.FOOT)
	hud.coach.position = Vector2((hud.root_size().x - TutorialCoach.W) * 0.5, 128.0)
	var c: Rect2 = hud.coach.get_global_rect()
	var r: Rect2 = mh.get_global_transform() * mh.radio_rect()
	var touch: bool = hud.touch_layout_active()
	hud._touch_layout_on = touch0
	hud.coach.active = was
	hud.coach.visible = was
	mh.free()
	md.free()
	_tc_off()
	_check("Radio: en celular queda bajo Primeros pasos sin taparlo y por encima del centro de la mira",
		touch and not r.intersects(c) and r.position.y >= c.end.y and r.end.y < mh_center_y(hud),
		"táctil %s · pasos hasta %.0f · radio %.0f a %.0f · centro %.0f" % [touch, c.end.y, r.position.y, r.end.y, mh_center_y(hud)])

func mh_center_y(hud: HUD) -> float:
	return hud.get_viewport().get_visible_rect().size.y * 0.5

func _test_radio_and_music() -> void:
	var bad: PackedStringArray = []
	for k: String in ["defend", "chase", "beacons"]:
		for part: String in ["_start", "_done"]:
			if RadioScript.lines(k + part).is_empty():
				bad.append(k + part)
	for id: String in RadioScript.LINES:
		for l: Array in RadioScript.LINES[id]:
			if String(l[1]).length() > 110:   # dos líneas en el panel
				bad.append("largo: " + id)
	var P := WaveDirector.Phase
	var tracks: bool = MusicDirector.track_for(P.IDLE, true, false) == "calma" and MusicDirector.track_for(P.SPAWNING, false, false) == "combate" \
		and MusicDirector.track_for(P.CLEARING, false, true) == "jefe" and MusicDirector.track_for(P.VICTORY, false, false) == "victoria" \
		and MusicDirector.track_for(P.CLEARING, true, true) == "calma"
	var files: bool = true
	for t: String in MusicDirector.LOOPS:
		var s := load(MusicDirector.DIR + t + ".mp3") as AudioStream
		files = files and s != null and s.get_length() > float(MusicDirector.LOOPS[t]) + 1.0
	_check("Radio y música: cada misión tiene voz al empezar y al terminar, los textos caben y cada pista dura más que su vuelta",
		bad.is_empty() and tracks and files and AudioServer.get_bus_index(&"Music") > 0, "faltan %s · pistas %s · archivos %s" % [bad, tracks, files])


## Al recargar la escena las Avispas se eliminan sin deactivate(): su turno de disparo debe volver.
func _test_drone_freed_firing() -> void:
	await _reset_gv3(Vector3(0.0, 0.0, 60.0))
	gv3.invulnerable_time = 999.0
	var base: int = DroneZombie._shooters
	var d: Zombie = await _spawn_zombie("drone", gv3.global_position - gv3.global_basis.z * 30.0)
	d.health = 5000.0
	d._attack_cd = 0.0
	var fired: bool = false
	for i: int in 240:
		await _frames(1)
		if (d as DroneZombie)._firing:
			fired = true
			break
	var radius: float = d.body_radius()
	d.queue_free()
	await _frames(2)
	gv3.invulnerable_time = 0.0
	_check("Avispa: eliminada mientras dispara devuelve su turno, y su radio de choque se puede leer",
		fired and DroneZombie._shooters == base and radius > 0.1,
		"disparó %s · turnos %d → %d · radio %.2f" % [fired, base, DroneZombie._shooters, radius])

# =====================================================================
# Combate de guerra y modo Resistencia (12-27)
# =====================================================================
## Cada disparo expulsa un casquillo, el impacto depende del material y el calibre da el tono.
func _test_war_shots() -> void:
	await _reset_gv3()
	var w := _weapons()
	w.heat = 0.0
	w.overheated = false
	var wd := WarDebris.instance()
	var c0: int = wd.live_casings()
	Input.action_press(IN.FIRE_PRIMARY)
	await _seconds(0.9)
	Input.action_release(IN.FIRE_PRIMARY)
	var shells: int = wd.live_casings() - c0
	await _seconds(1.2)
	var landed: int = 0
	for c: Dictionary in wd._casings:
		if c.t >= 0.0 and c.b >= 2 and absf((c.p as Vector3).y - float(c.y)) < 0.05:
			landed += 1
	var wall := StaticBody3D.new()
	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.material_override = load("res://art/env/m_steel.tres")
	wall.add_child(box)
	var plain := StaticBody3D.new()
	var runner: Zombie = await _spawn_zombie("runner", Vector3(-80, 0, 60))
	var guard: Zombie = await _spawn_zombie("guard", Vector3(-70, 0, 60))
	var kinds: Array = [FX.surface_of(wall), FX.surface_of(plain), FX.surface_of(runner), FX.surface_of(guard), FX.surface_of(gv3), FX.surface_of(null)]
	var mats: bool = kinds == [FX.Surface.METAL, FX.Surface.CONCRETE, FX.Surface.FLESH, FX.Surface.METAL, FX.Surface.METAL, FX.Surface.METAL]
	var m0: int = wd.live_marks()
	FX.impact_on(FX.Surface.FLESH, Vector3(-80, 2, 60), Vector3.BACK, Color.ORANGE, false)
	var flesh_clean: bool = wd.live_marks() == m0
	FX.impact_on(FX.Surface.CONCRETE, Vector3(-80, 2, 60), Vector3.BACK, Color.ORANGE, false)
	FX.impact_on(FX.Surface.CONCRETE, Vector3(-80, 0, 60), Vector3.UP, Color.ORANGE, true)
	var marked: bool = wd.live_marks() == m0 + 2
	for z: Zombie in [runner, guard]:
		z.deactivate()
		z.queue_free()
	wall.free()
	plain.free()
	var light: float = w.heavy_pitch()
	gv3.apply_chassis(_chassis("titan01"))
	await _frames(3)
	var deep: float = w.heavy_pitch()
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(3)
	_check("Guerra: casquillos que caen al suelo, impacto según metal, concreto o carne, y el robot pesado suena más grave",
		shells >= 5 and landed >= 3 and mats and flesh_clean and marked and deep < light - 0.05,
		"casquillos %d · en el suelo %d · materiales %s · marcas %s/%s · tono %.2f → %.2f" % [shells, landed, kinds, flesh_clean, marked, light, deep])

## La hoja toca la piel (no el centro), deja el corte al rojo, se clava y frena contra lo macizo; el daño no cambia.
func _test_war_blade() -> void:
	await _reset_gv3()
	gv3.loadout.set_loadout(Loadout.Set.BLADE)
	var ms := _melee()
	var step: MeleeStep = ms.data.combo[0]
	var res: Dictionary = {}
	var wd := WarDebris.instance()
	for id: String in ["runner", "brute"]:
		var z: Zombie = await _spawn_zombie(id, gv3.global_position + Vector3(0, 0, -7))
		z.set_physics_process(false)
		z.health = 5000.0
		z.plates = 0.0
		ms._hit_this_swing.clear()
		ms._contact_this_swing = false
		ms._chain_hits = 0
		ms.last_label = "combo"
		ms._charge_mult = 1.0
		gv3.velocity = Vector3(0, 0, -20)
		var c0: int = wd.live_cuts()
		var p: Vector3 = ms.contact_point(z, z.get_aim_point())
		ms._apply_hit(z, step, Vector3.FORWARD)
		res[id] = {"off": p.distance_to(z.get_aim_point()), "cut": wd.live_cuts() - c0, "bite": ms.bite, "v": absf(gv3.velocity.z), "dmg": 5000.0 - z.health, "stop": ms.last_hitstop}
		z.deactivate()
		z.queue_free()
		await _seconds(0.3)
	var free: bool = is_zero_approx(ms.bite)
	await _seconds(WarDebris.CUT_LIFE + 0.2)
	var a: Dictionary = res.runner
	var b: Dictionary = res.brute
	_reset_gv3()
	_check("Guerra: el corte sale en la piel y queda al rojo; contra un Blindado la hoja se clava más, frena y congela más, con el mismo daño",
		a.off > 0.5 and b.off > a.off and a.cut == 1 and b.cut == 1 and b.bite > a.bite and b.v < a.v - 2.0 and b.stop > a.stop \
			and is_equal_approx(a.dmg, b.dmg) and free and wd.live_cuts() == 0,
		"Enjambre %s · Blindado %s · suelta %s · cortes vivos %d" % [a, b, free, wd.live_cuts()])

func _test_endurance_run() -> void:
	var d: WaveDirector = await _level_setup()
	var hud := main.get_node("HUD") as HUD
	var lb: Leaderboard = hud.leaderboard
	lb.path = "user://test_top.cfg"
	DirAccess.remove_absolute(lb.path)
	var calls: Array = []
	lb.sink = func(fn: String, a: Dictionary) -> Dictionary:
		calls.append([fn, a])
		return {"ok": true, "partida": "p1", "filas": [], "mio": null, "puesto": 4, "puesto_hoy": 2}
	hud._begin_endurance()
	await _frames(2)
	var begun: bool = d.endurance and d.lives == 3 and d.level == null and lb.run_id == "p1" and calls[0][0] == "top_empezar"
	# Puntos: cadena, tiempo con tope, oleada superada y sin daño. Sin su tick: sin horda, la oleada acabaría sola.
	d.set_physics_process(false)
	d.wave = 2
	d.phase = WaveDirector.Phase.CLEARING
	var z: Zombie = await _spawn_zombie("runner", Vector3(-20, 0, 60))
	for i: int in 3:
		d._on_zombie_died(z)
	var kills_ok: bool = d.points.kills == 60 and d.points.chain == 3 and d.chain == 3 and is_equal_approx(d.chain_mult(), 1.1)
	d._tick_endurance(WaveDirector.CHAIN_WINDOW + 0.1)
	var broke: bool = d.chain == 0 and d.best_chain == 3
	for i: int in 200:
		d._tick_endurance(1.0)
	var t_pts: int = d.points.time
	var capped: bool = t_pts >= 180 and t_pts <= 184
	d._wave_hurt = false
	d._on_wave_cleared()
	var clean: bool = d.points.clear == 100 and d.points.flawless == 200
	d._pending_picks.clear()
	d.wave = 7
	d._begin_wave()
	var threat: bool = Zombie.threat > 1.2
	hud._on_player_damaged(10.0, Vector3.ZERO)
	d._on_wave_cleared()
	clean = clean and d.points.clear == 100 + 400 and d.points.flawless == 200
	var sum: int = 0
	for k: String in d.points:
		sum += d.points[k]
	var adds: bool = sum == d.score
	d.restart_wave()
	var no_restart: bool = d.wave == 8
	hud._close_picker()
	# Tres caídas: las dos primeras reaparecen, la tercera termina.
	var overs: Array = []
	var cb := func() -> void: overs.append(1)
	d.endurance_over.connect(cb)
	gv3.respawn_delay = 0.3
	for i: int in 2:
		gv3._die()
		await _seconds(0.7)
	var back: bool = gv3.alive and d.lives == 1 and overs.is_empty()
	gv3._die()
	await _seconds(0.8)
	var over: bool = not gv3.alive and d.lives == 0 and overs.size() == 1 and d.phase == WaveDirector.Phase.OVER
	var frozen: int = d.score
	d._on_zombie_died(z)
	d._tick_endurance(1.0)
	var still: bool = d.score == frozen
	await _seconds(HUD.RESULT_DELAY_S + 0.8)
	var er: EnduranceResult = hud.endurance_result
	var shown: bool = er.visible and hud.is_result_open() and er.data.score == frozen and lb.best() == frozen and not er._again.disabled
	er._name.text = "  Ñandú   7 <b>"
	er.publish()
	await _frames(3)
	var sent: Array = calls.filter(func(c: Array) -> bool: return c[0] == "top_enviar")
	var pub: bool = sent.size() == 1 and sent[0][1].p_apodo == "Ñandú 7 b" and sent[0][1].p_partida == "p1" and int(sent[0][1].p_puntos) == frozen \
		and er._publish.disabled and er._status.text.contains("puesto 2")
	er.publish()
	pub = pub and calls.filter(func(c: Array) -> bool: return c[0] == "top_enviar").size() == 1
	er._again.pressed.emit()
	await _frames(3)
	var again: bool = gv3.alive and not er.visible and d.endurance and d.lives == 3 and d.score == 0 and is_equal_approx(Zombie.threat, 1.0)
	d.start()
	var off: bool = not d.endurance and d.lives == 0
	gv3.no_respawn = false
	gv3.respawn_delay = 2.5
	d.endurance_over.disconnect(cb)
	d.set_physics_process(true)
	z.deactivate()
	z.queue_free()
	lb.sink = Callable()
	DirAccess.remove_absolute(lb.path)
	lb.path = Leaderboard.PATH
	_level_teardown(d)
	_check("Resistencia: 3 vidas, puntos por cadena, tiempo con tope y oleada sin daño; la tercera caída termina, se publica una vez y OTRA VEZ empieza de cero",
		begun and kills_ok and broke and capped and clean and threat and adds and no_restart and back and over and still and shown and pub and again and off,
		"empieza %s · bajas %s %s · cadena %s · tiempo %d %s · oleada %s · fuerza %s · suma %s · sin reinicio %s · reaparece %s · termina %s · quieto %s · pantalla %s · publica %s %s · otra vez %s · normal %s" % [
			begun, kills_ok, d.points, broke, t_pts, capped, clean, threat, adds, no_restart, back, over, still, shown, pub, er._status.text, again, off])

func _test_endurance_hangar() -> void:
	var d: WaveDirector = await _level_setup()
	var hud := main.get_node("HUD") as HUD
	var hs := _hs()
	hs.open(hud._chassis_list, gv3.chassis, false, false)
	hs._endurance_btn.pressed.emit()
	var picked: bool = hs.chosen_endurance() and hs.chosen_level() == null
	var bad: Array = []
	for s: Vector2 in [Vector2(2340, 1080), Vector2(1920, 1080), Vector2(1920, 1440)]:
		bad.append_array(hs.layout_problems(s))
		var r: Dictionary = hs.layout_for(s)
		var need: float = hs._rows[0].custom_minimum_size.y * hs._rows.size() + 8.0 * (hs._rows.size() - 1)
		if (r.modes as Rect2).intersects(r.ranks) or (r.ranks as Rect2).intersects(r.list) or need > (r.list as Rect2).size.y + 1.0:
			bad.append([s, "resistencia"])
		if hs._endurance_btn.get_combined_minimum_size().x + hs._top_btn.get_combined_minimum_size().x + 8.0 > (r.ranks as Rect2).size.x:
			bad.append([s, "texto"])
	hs._mode_buttons[1].pressed.emit()
	var other: bool = not hs.chosen_endurance()
	hs.open_top()
	await _frames(2)
	var top: bool = hs.is_top_open() and hs.covered and hs._top_board.note() == Leaderboard.error_text("apagado")
	hs.close_top()
	top = top and not hs.covered
	hs.close(true)
	hs.open(hud._chassis_list, gv3.chassis, false, true)
	hs.level_number = HangarScreen.ENDURANCE
	var hidden: bool = not hs._rank_bar.visible and not hs.chosen_endurance()
	hs.level_number = 1
	hs.close(true)
	hud._close_picker()
	_level_teardown(d)
	_check("Resistencia: se elige en el hangar sin solapes, el TOP abre encima y entre oleadas no aparece",
		picked and bad.is_empty() and other and top and hidden, "elige %s · solapes %s · cambia %s · TOP %s · oculto %s" % [picked, bad, other, top, hidden])

func _test_leaderboard_client() -> void:
	var lb := Leaderboard.new()
	add_child(lb)
	lb.path = "user://test_top2.cfg"
	DirAccess.remove_absolute(lb.path)
	var id: String = lb.player_id()
	var keeps: bool = id.length() == 36 and lb.player_id() == id and id != Telemetry.player_id()
	var names: bool = Leaderboard.clean_nick("  a  b\n<x> ") == "a bx" and Leaderboard.clean_nick("12345678901234567") == "12345678901234" and Leaderboard.clean_nick("🔥") == ""
	var best: bool = lb.record(500) and not lb.record(400) and lb.best() == 500
	var quiet: Dictionary = await lb.fetch("hoy")   # en pruebas nunca sale a la red
	var off: bool = not lb.enabled() and quiet.error == "apagado"
	lb.sink = func(_f: String, _a: Dictionary) -> Dictionary: return {"ok": false, "error": "red"}
	await lb.begin_run()
	var short: Dictionary = await lb.submit("ab", {})
	var late: Dictionary = await lb.submit("Piloto", {"score": 5})
	var errs: bool = short.error == "apodo" and late.error == "partida" and lb.run_id == ""
	DirAccess.remove_absolute(lb.path)
	lb.queue_free()
	_check("TOP: apodo limpio, marca local, número propio distinto al de la medición y sin red no se pierde ni se publica nada",
		keeps and names and best and off and errs, "número %s · apodos %s · marca %s · sin red %s · errores %s" % [keeps, names, best, off, errs])

func _test_endurance_result_ui() -> void:
	var b := RankBoard.new()
	add_child(b)
	var rows: Array = []
	for i: int in 10:
		rows.append({"n": i + 1, "apodo": "Piloto %d" % i, "chasis": "gv3", "oleada": 9, "puntos": 9000 - i, "yo": false})
	b.fill({"ok": true, "filas": rows, "mio": {"n": 31, "apodo": "Yo", "chasis": "sr5", "oleada": 3, "puntos": 50, "yo": true}})
	var with_me: int = b.row_count()
	rows[2].yo = true
	b.fill({"ok": true, "filas": rows, "mio": rows[2]})
	var inside: int = b.row_count()
	b.fill({"ok": true, "filas": [], "mio": null})
	var empty: bool = b.row_count() == 0 and b.note().contains("libre")
	b.fill({"ok": false, "error": "red"})
	var err: bool = b.note() == Leaderboard.error_text("red")
	b.queue_free()
	_check("TOP: 10 puestos, el propio debajo si quedó fuera, y mensajes claros sin datos o sin red",
		with_me == 11 and inside == 10 and empty and err and RankBoard.chassis_name("sr5") != "—", "fuera %d · dentro %d · vacío %s · error %s" % [with_me, inside, empty, err])

# =====================================================================
# E14 · Combate: misiles, fijación múltiple, munición, combos de 5 y disparo a quemarropa
# =====================================================================
func _e14_ready() -> WeaponSystem:
	gv3.apply_chassis(_chassis("gv3"))
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	for z: Node in get_tree().get_nodes_in_group(&"enemies"):
		if z is Zombie:
			z.queue_free()
	_clear_build(gv3.get_node("Build") as BuildManager)
	await _frames(3)
	var w := _weapons()
	w.heat = 0.0
	w.overheated = false
	w._salvo_cd = 0.0
	w._salvo_left = 0
	w._secondary_cd = 0.0
	w.clear_marks()
	w._set_target(null, false)
	var hud := main.get_node("HUD") as HUD
	if hud.is_picker_open():
		hud.hangar_screen.close(true)   # con el hangar abierto la salva está bloqueada
	GameFeelManager.reset_hitstop_budget()
	gv3.max_health = 99999.0
	gv3.health = 99999.0
	return w

## Zombis quietos en abanico frente al GV-3.
func _e14_row(n: int, dist: float, hp: float) -> Array[Zombie]:
	var out: Array[Zombie] = []
	for i: int in n:
		var z: Zombie = await _spawn_zombie("runner", Vector3(-80.0 + (float(i) - float(n - 1) * 0.5) * 4.0, 0.0, 95.0 - dist))
		z.set_physics_process(false)
		z.health = hp
		out.append(z)
	return out

func _e14_free(zs: Array[Zombie]) -> void:
	for z: Zombie in zs:
		if is_instance_valid(z):
			z.queue_free()
	await _frames(2)

func _test_e14_missile_flight() -> void:
	var w: WeaponSystem = await _e14_ready()
	var zs: Array[Zombie] = await _e14_row(2, 45.0, 5000.0)
	var p := Projectile.fire(gv3, Vector3(-80.0, 9.0, 92.0), Vector3(0.2, 1.0, 0.0), 58.0, {"damage": 40.0, "splash_radius": 5.0,
		"shape": "missile", "size": 0.42, "length": 2.8, "lifetime": 4.0, "homing": zs[0], "turn_rate": 5.0})
	var dark: bool = not p._flame.visible
	var puffs: int = CombatFX.puffs_made
	var blasts: int = CombatFX.blasts
	await _frames(12)
	var lit: bool = p._active and p._flame.visible
	zs[0].health = 1.0
	zs[0].take_damage(50.0, zs[0].get_aim_point())   # el blanco cae en pleno vuelo
	await _frames(2)
	var moved_on: bool = p.homing_target == zs[1]
	await _seconds(1.6)
	var hurt: bool = is_instance_valid(zs[1]) and zs[1].health < 5000.0
	var trail: int = CombatFX.puffs_made - puffs
	await _e14_free(zs)
	_check("E14: el misil sale sin motor, enciende, deja estela, cambia de blanco si el suyo cae y explota",
		dark and lit and moved_on and hurt and trail > 12 and CombatFX.blasts > blasts and w != null,
		"apagado %s · encendido %s · cambia %s · daño %s · nubes %d" % [dark, lit, moved_on, hurt, trail])

func _test_e14_multi_lock() -> void:
	var w: WeaponSystem = await _e14_ready()
	var zs: Array[Zombie] = await _e14_row(5, 30.0, 5000.0)
	gv3.camera_rig.yaw = 0.0
	gv3.camera_rig.pitch = 0.0
	await _frames(4)
	var fired: Array[int] = []
	var cb := func(n: int) -> void: fired.append(n)
	w.salvo_fired.connect(cb)
	Input.action_press(IN.SALVO)
	await _seconds(0.9)
	var marked: int = w.marks.size()
	var held: bool = fired.is_empty() and w.is_marking()
	Input.action_release(IN.SALVO)
	await _seconds(2.6)
	w.salvo_fired.disconnect(cb)
	var hit: int = 0
	for z: Zombie in zs:
		hit += 1 if is_instance_valid(z) and z.health < 5000.0 else 0
	await _e14_free(zs)
	_check("E14: mantener la salva marca enemigos, al soltar se lanza y los misiles se reparten",
		marked == 5 and held and fired.size() == 1 and hit >= 4 and w.marks.is_empty(),
		"marcados %d · espera %s · salvas %s · alcanzados %d de 5" % [marked, held, fired, hit])

func _test_e14_ammo() -> void:
	var w: WeaponSystem = await _e14_ready()
	var shapes: Dictionary = {}
	var cases: Dictionary = {}
	for id: String in ["gv3", "sr5", "titan_v"]:
		gv3.apply_chassis(_chassis(id))
		await _frames(8)
		w.heat = 0.0
		var before: int = WarDebris.instance()._ci
		await _press(IN.FIRE_PRIMARY, 0.8)
		cases[id] = posmod(WarDebris.instance()._ci - before, WarDebris.CASINGS)   # lista circular
		shapes[id] = [w.gun_shape(0), w.gun_shape(1)]
	gv3.apply_chassis(_chassis("gv3"))
	await _frames(4)
	_check("E14: cada robot tiene su munición; las armas de balas botan casquillos y las de haz no",
		int(cases.gv3) > 0 and int(cases.titan_v) > 0 and int(cases.sr5) == 0 and shapes.gv3 != shapes.sr5 and shapes.gv3 != shapes.titan_v,
		"casquillos %s · munición %s" % [cases, shapes])

func _test_e14_combo_poses() -> void:
	var bad: PackedStringArray = []
	var last_time: Dictionary = {}
	for id: String in ["gv3", "sr5", "titan_v", "titan01", "ignis01", "kage_pyro", "m9_valkyr"]:
		var c: ChassisData = _chassis(id)
		var kinds: Dictionary = {}
		var sum: float = 0.0
		for s: MeleeStep in c.melee.combo:
			kinds[s.sweep] = true
			sum += s.total_time()
			# El corte de la postura cae dentro de la ventana que daña.
			if not is_equal_approx(MeleePoses.remap(s.startup, s), MeleePoses.T_WIND) or not is_equal_approx(MeleePoses.remap(s.startup + s.active, s), MeleePoses.T_FOLLOW):
				bad.append(id + " ventana")
		last_time[id] = snappedf(sum, 0.01)
		if c.melee.combo.size() != 5 or kinds.size() < 4:
			bad.append("%s %d golpes, %d posturas" % [id, c.melee.combo.size(), kinds.size()])
	var heavy_slow: bool = float(last_time.titan01) > float(last_time.titan_v) and float(last_time.titan_v) > float(last_time.gv3) and float(last_time.gv3) > float(last_time.sr5)
	_check("E14: los 7 robots encadenan 5 ligeros con al menos 4 posturas, y a más masa más lento el combo",
		bad.is_empty() and heavy_slow, "fallos %s · duración (s) %s" % [bad, last_time])

func _test_e14_low_bounce() -> void:
	await _e14_ready()
	var z: Zombie = await _spawn_zombie("runner", Vector3(-80.0, 0.0, 60.0))
	z.health = 1e6
	await _frames(6)
	var floor_y: float = z.global_position.y
	z.take_damage(1.0, z.get_aim_point(), Vector3(0.0, 19.0, -3.0), true, gv3.global_position, 2.0, 0.0)
	var landed: bool = false
	var peak: float = 0.0
	var hop: float = 0.0
	for i: int in 150:
		await _frames(1)
		var h: float = z.global_position.y - floor_y
		if z._bounced:
			landed = true
			hop = maxf(hop, h)
		else:
			peak = maxf(peak, h)
	var down: bool = z.state != Zombie.Z.AIRBORNE
	z.queue_free()
	await _frames(2)
	_check("E14: el derribado rebota una vez y bajo (sin malabares altos)", landed and down and peak < 3.6 and hop > 0.03 and hop < 0.7,
		"lanzado %.2f m · rebote %.2f m · termina en el suelo %s" % [peak, hop, down])

# =====================================================================
# E16 · Impacto y vuelo: humo pesado, onda de presión, restos ardiendo, propulsores, cadena aérea y cámara
# =====================================================================
func _test_e16_smoke_and_dome() -> void:
	await _e14_ready()
	var at: Vector3 = gv3.global_position + Vector3(0.0, 4.0, -60.0)
	var p0: int = CombatFX.plumes_made
	var d0: int = FX.domes_made
	FX.explosion(at, 3.0)
	var small: bool = CombatFX.plumes_made == p0 and FX.domes_made == d0
	for i: int in FX.MAX_DOMES + 3:
		FX.explosion(at, 8.0)
	var made: int = CombatFX.plumes_made - p0
	var capped: bool = FX._domes.size() == FX.MAX_DOMES
	# En perfil bajo el humo dura menos.
	var ps: float = FX.particle_scale
	FX.particle_scale = 1.0
	var long: float = CombatFX.plume_life()
	FX.particle_scale = 0.5
	var short: float = CombatFX.plume_life()
	FX.particle_scale = ps
	await _seconds(0.9)
	var gone: bool = FX._domes.all(func(m: MeshInstance3D) -> bool: return not m.visible)
	_check("E16: solo las explosiones grandes dejan columna de humo y onda; las ondas tienen tope y se apagan",
		small and made >= FX.MAX_DOMES * 4 and capped and gone and short < long * 0.6 and long > 5.0,
		"chica %s · nubes %d · tope %s · apagadas %s · humo %.1f/%.1f s" % [small, made, capped, gone, long, short])

func _test_e16_boss_wreck() -> void:
	await _e14_ready()
	var b: BossZombie = await _spawn_boss_test(gv3.global_position + Vector3(0.0, 0.0, -45.0))
	b.set_physics_process(false)
	var n0: int = BurningWreck.live()
	var part: BossPart = b.parts[&"mace"]
	part.take_damage(99999.0, part.global_position)
	var w: BurningWreck = BurningWreck._live.back() if BurningWreck.live() > n0 else null
	var has: bool = w != null and w.pieces() > 0
	var hidden: bool = not part.hide_nodes[0].visible
	var p0: int = CombatFX.plumes_made
	await _seconds(2.2)
	var landed: bool = w != null and is_instance_valid(w) and not w._flying and w.global_position.y < b.global_position.y + part.radius
	var burns: bool = CombatFX.plumes_made - p0 > 5
	for i: int in BurningWreck.MAX_LIVE + 3:
		BurningWreck.fire(gv3.global_position + Vector3(i, 0.0, -50.0), 1.0, 0.6)
	var capped: bool = BurningWreck.live() <= BurningWreck.MAX_LIVE
	await _seconds(0.9)
	var over: bool = BurningWreck.live() == 0
	b.queue_free()
	await _frames(2)
	_check("E16: la maza del Coloso sale volando, cae y sigue ardiendo; los focos tienen tope y se apagan",
		has and hidden and landed and burns and capped and over,
		"piezas %s · oculta %s · en el suelo %s · arde %s · tope %s · fin %s" % [has, hidden, landed, burns, capped, over])

func _test_e16_jets() -> void:
	await _e14_ready()
	var out: PackedStringArray = []
	for id: String in ["gv3", "titan01", "ignis01", "sr5", "kage_pyro", "titan_v", "m9_valkyr"]:
		gv3.apply_chassis(_chassis(id))
		await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
		await _seconds(0.4)
		var j: Thrusters = gv3._jets
		var cold0: float = j.cold
		# E19: caminar y deslizar no enciende nada; las franjas del casco siguen apagadas.
		Input.action_press(&"move_forward")
		await _seconds(1.3)
		var lit: int = 0
		for f: Node3D in gv3._flames_robot + gv3._foot_jets:
			lit += int(f.visible)
		var trim := gv3.visual.get_meta(&"trim", null) as StandardMaterial3D
		var sober: bool = gv3.is_skating() and lit == 0 and (trim == null or trim.emission_energy_multiplier < 0.3)
		Input.action_press(&"sprint")
		await _seconds(0.7)
		var burn_lit: int = 0
		for f: Node3D in gv3._flames_robot:
			burn_lit += int(f.visible)
		var warm: bool = cold0 > 0.9 and j.cold < 0.05 and j.glow > 0.1 and burn_lit > 0 and (trim == null or trim.emission_energy_multiplier > 0.8)
		Input.action_release(&"move_forward")
		Input.action_release(&"sprint")
		var chest: int = gv3.visual.find_children("RetroFX*", "", true, false).size()
		if not (sober and warm and chest == 0):
			out.append("%s: desliza %s llamas %d · con BOOST frío %.2f→%.2f brillo %.2f llamas %d · pecho %d" % [id, gv3.is_skating(), lit, cold0, j.cold, j.glow, burn_lit, chest])
	gv3.apply_chassis(_chassis("gv3"))
	_check("E19: en los 7 robots deslizar no enciende propulsores ni franjas; BOOST enciende la mochila y no hay chorros en el pecho",
		out.is_empty(), "todos" if out.is_empty() else " · ".join(out))

## Con dos armas nada golpea (acciones sueltas, tecla F, toque de ATAQUE); con la espada, sí. La habilidad vale siempre.
func _test_e19_guns_cannot_swing() -> void:
	var out: Array[String] = []
	var rec := func(l: String) -> void: out.append(l)
	_melee().attack_started.connect(rec)
	await _reset_gv3()
	for a: StringName in [IN.MELEE, IN.HEAVY]:
		Input.action_press(a)
		await _seconds(0.3)
		Input.action_release(a)
		await _seconds(0.3)
	_key_event(KEY_F, true)
	await _seconds(0.05)
	_key_event(KEY_F, false)
	await _seconds(0.4)
	Input.action_press(IN.JUMP_ASCEND)
	await _seconds(0.4)
	Input.action_release(IN.JUMP_ASCEND)
	Input.action_press(IN.HEAVY)
	await _seconds(0.2)
	Input.action_release(IN.HEAVY)
	await _seconds(1.5)
	var guns: int = out.size()
	# Táctil: sin CORTE y sin espada automática con armas; ambos con la espada.
	await _reset_gv3()
	var tc := _moba_on()
	var e := _activate("Enemy_Static", Vector3(-80.0, 0.0, 91.0))
	await _frames(4)
	var seen := func() -> Array:
		tc._layout()
		var melee: bool = false
		var swap: String = ""
		for b: Dictionary in tc._buttons:
			if b.id == &"melee":
				melee = tc._button_visible(b)
			elif b.id == &"swap":
				swap = String(b.label)
		return [melee, swap, tc.auto_melee_ready()]
	var t_guns: Array = seen.call()
	await _tap(IN.SWAP_ARMS)
	await _frames(2)
	var t_blade: Array = seen.call()
	_park(e)
	_moba_off()
	Input.action_press(IN.MELEE)
	await _frames(2)
	Input.action_release(IN.MELEE)
	await _frames(3)
	var swings: bool = out.size() == guns + 1
	# Salva en mitad del golpe: no sale.
	var w := gv3.get_node("WeaponSystem") as WeaponSystem
	w._salvo_cd = 0.0
	w.heat = 0.0
	Input.action_press(IN.SALVO)
	await _frames(2)
	Input.action_release(IN.SALVO)
	await _frames(2)
	var no_salvo: bool = w._salvo_cd <= 0.0 and w._salvo_left == 0
	await _reset_gv3()
	await _seconds(0.5)
	_melee().special_cooldown = 0.0
	out.clear()
	await _tap(IN.SPECIAL)
	await _frames(3)
	var special: bool = out == ["special"]
	_melee().attack_started.disconnect(rec)
	await _seconds(1.5)
	_check("E19: con dos armas no se golpea (ni tecla, ni F, ni toque); con la espada sí, sin salva a mitad del golpe; la habilidad vale siempre",
		guns == 0 and t_guns == [false, "ESPADA", false] and t_blade == [true, "ARMAS", true] and swings and no_salvo and special,
		"golpes con armas %d · táctil armas %s / espada %s · golpea %s · sin salva %s · habilidad %s" % [guns, t_guns, t_blade, swings, no_salvo, special])

## Un aliado de cerca saca la espada y al alejarse vuelve a las armas.
func _test_e19_ally_swaps() -> void:
	await _reset_gv3()
	var squad := SquadController.new()
	squad.leader = gv3
	main.add_child(squad)
	await squad.set_count(1)
	await _frames(10)
	var a: MechaController = squad.allies[0]
	var z: Zombie = await _spawn_zombie("brute", a.global_position + Vector3(0.0, 0.0, -6.0))
	z.set_physics_process(false)
	z.health = 1e6
	var near: bool = false
	for i: int in 180:
		await _frames(1)
		near = near or a.loadout.blade_active()
	z.global_position = a.global_position + Vector3(0.0, 0.0, -45.0)
	var far: bool = false
	for i: int in 40:
		await _frames(1)
		far = far or not a.loadout.blade_active()
	z.queue_free()
	await squad.set_count(0)
	squad.queue_free()
	await _frames(3)
	_check("E19: el aliado de cuerpo a cuerpo saca la espada de cerca y vuelve a las armas de lejos", near and far, "cerca %s · lejos %s" % [near, far])

func _e16_air() -> AirChain:
	gv3.global_position = Vector3(-80.0, 30.0, 95.0)
	gv3.velocity = Vector3.ZERO
	gv3.state_machine.transition_to(&"Airborne", {})
	await _frames(3)
	gv3.air_chain._show_t = 0.0
	gv3.air_chain.reset()
	return gv3.air_chain

func _test_e16_air_chain() -> void:
	var w: WeaponSystem = await _e14_ready()
	var zs: Array[Zombie] = await _e14_row(3, 8.0, 90000.0)
	var ml := gv3.get_node("MeleeSystem") as MeleeSystem
	var a: AirChain = await _e16_air()
	var ended: Array = []
	var cb := func(n: int, k: float) -> void: ended.append([n, k])
	a.finished.connect(cb)
	ml.special_cooldown = ml.data.special_cooldown
	var cd0: float = ml.special_cooldown
	var t0: int = Engine.get_physics_frames()
	gv3.energy = 60.0
	gv3.state_machine.transition_to(&"QuickBoost", {})
	await _frames(4)
	w.fired.emit(true)
	var two: bool = a.count() == 2 and a.showing()
	gv3.state_machine.transition_to(&"QuickBoost", {})
	await _frames(4)
	w.use_salvo()
	var four: bool = a.count() == 4 and a.text() == "DASH > CAÑÓN > DASH > SALVA"
	var saved: float = cd0 - ml.special_cooldown - float(Engine.get_physics_frames() - t0) / Engine.physics_ticks_per_second
	w._salvo_left = 0
	gv3.global_position = Vector3(-80.0, 9.0, 95.0)
	gv3.velocity = Vector3.ZERO
	for z: Zombie in zs:
		z.health = 90000.0
	gv3.state_machine.transition_to(&"MeleeAttack", {"kind": &"plunge"})
	await _seconds(1.2)
	var chain_dmg: float = 90000.0 - zs[1].health
	var closed: bool = ended.size() == 1 and ended[0][0] == 5 and absf(float(ended[0][1]) - 1.75) < 0.01
	# La misma caída sin cadena, para comparar el daño.
	a._show_t = 0.0
	a.links.clear()
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	w._salvo_left = 0
	await _e14_free(zs)   # otros enteros: los de antes quedaron rotos y reciben más
	zs = await _e14_row(3, 8.0, 90000.0)
	a = await _e16_air()
	gv3.global_position = Vector3(-80.0, 9.0, 95.0)
	await _frames(1)
	gv3.state_machine.transition_to(&"MeleeAttack", {"kind": &"plunge"})
	await _seconds(1.2)
	var plain: float = 90000.0 - zs[1].health
	a.finished.disconnect(cb)
	await _e14_free(zs)
	var full: float = ml.data.special_cooldown * ml.special_cooldown_mult
	_check("E16: dash, cañón, dash y salva en el aire suman 4, adelantan la habilidad y la caída pega más",
		two and four and closed and saved > full * 0.25 and saved < full * 0.36 and plain > 0.0 and chain_dmg > plain * 1.6,
		"dos %s · cuatro %s [%s] · cierre %s · recarga −%.1f de %.1f s · daño %d contra %d" % [two, four, a.text(), ended, saved, full, int(chain_dmg), int(plain)])

func _test_e16_chain_rules() -> void:
	var w: WeaponSystem = await _e14_ready()
	var dummies: Array[Node] = []
	var a: AirChain = await _e16_air()
	for d: Node in get_tree().get_nodes_in_group(&"enemies"):   # los muñecos de práctica también cuentan
		if d is DummyEnemy:
			d.remove_from_group(&"enemies")
			dummies.append(d)
	await _frames(1)
	w.fired.emit(true)
	var needs_enemy: bool = a.count() == 0
	var zs: Array[Zombie] = await _e14_row(1, 20.0, 9000.0)
	a = await _e16_air()
	w.fired.emit(true)
	w.fired.emit(true)
	var no_repeat: bool = a.count() == 1
	w.salvo_fired.emit(8)
	var two: bool = a.count() == 2
	gv3.global_position.y = 60.0
	await _seconds(AirChain.WINDOW + 0.2)
	var expires: bool = a.count() == 0
	await _reset_gv3(Vector3(-80.0, 0.0, 95.0))
	await _frames(5)
	w.fired.emit(true)
	w.salvo_fired.emit(8)
	var ground: bool = a.count() == 0
	await _e14_free(zs)
	for d: Node in dummies:
		d.add_to_group(&"enemies")
	_check("E16: la cadena exige un enemigo cerca, alternar y estar en el aire; si tardas, caduca",
		needs_enemy and no_repeat and two and expires and ground,
		"enemigo %s · sin repetir %s · suma %s · caduca %s · en el suelo no %s" % [needs_enemy, no_repeat, two, expires, ground])

func _test_e16_boss_camera() -> void:
	await _e14_ready()
	var cam: CameraRig = gv3.camera_rig
	cam.yaw = 0.0
	cam.pitch = 0.0
	await _seconds(0.3)
	var calm: bool = cam.boss_k < 0.02
	var d0: float = cam._desired_len
	var b: BossZombie = await _spawn_boss_test(gv3.global_position + Vector3(0.0, 0.0, -40.0))
	b.set_physics_process(false)
	await _seconds(2.0)
	var wide: bool = cam.boss_k > 0.8 and cam._desired_len > d0 + 2.0
	var aim_kept: bool = absf(angle_difference(cam.yaw, 0.0)) < 0.02 and absf(cam.pitch) < 0.02
	cam.yaw = PI
	await _seconds(2.0)
	var back: bool = cam.boss_k < 0.1
	b.queue_free()
	cam.yaw = 0.0
	await _frames(2)
	_check("E16: con el Coloso delante la cámara abre el plano sin mover la mira, y vuelve al darle la espalda",
		calm and wide and aim_kept and back, "sin jefe %s · abre %s (%.1f→%.1f m) · mira %s · vuelve %s" % [calm, wide, d0, cam._desired_len, aim_kept, back])

# =====================================================================
# E17 · Fuego doble, partes que saltan y habilidad que se carga
# =====================================================================
func _test_e17_dual_fire() -> void:
	var bad: PackedStringArray = []
	var info: Dictionary = {}
	for id: String in ["gv3", "sr5", "m9_valkyr"]:
		var w: WeaponSystem = await _e14_ready()
		gv3.apply_chassis(_chassis(id))
		await _frames(8)
		gv3.camera_rig.yaw = 0.0
		w.touch_layout = false
		w.heat = 0.0
		w._secondary_cd = 0.0
		w.dual_shots = 0
		Input.action_press(IN.FIRE_PRIMARY)
		await _seconds(0.9)
		var alone: int = w.dual_shots
		w.heat = 0.0
		Input.action_press(IN.FIRE_SECONDARY)
		await _seconds(0.5)
		var on: bool = w.dual_firing
		await _seconds(0.7)
		Input.action_release(IN.FIRE_PRIMARY)
		Input.action_release(IN.FIRE_SECONDARY)
		await _frames(3)
		info[id] = [alone, w.dual_shots]
		if alone != 0 or w.dual_shots < 3 or not on or w.dual_firing:
			bad.append(id)
	var w2: WeaponSystem = await _e14_ready()
	w2.touch_layout = true
	w2.dual_shots = 0
	Input.action_press(IN.FIRE_PRIMARY)
	await _seconds(1.4)
	Input.action_release(IN.FIRE_PRIMARY)
	w2.touch_layout = false
	await _frames(3)
	_check("E17: con los dos gatillos disparan ambos brazos; con uno, solo el suyo; en celular entra al mantener ATAQUE",
		bad.is_empty() and w2.dual_shots > 0, "fallos %s · tiros del otro brazo [solo, doble] %s · celular %d" % [bad, info, w2.dual_shots])

func _test_e17_arm_off() -> void:
	await _e14_ready()
	var z: Zombie = await _spawn_zombie("brute", Vector3(-80.0, 0.0, 75.0))
	z.set_physics_process(false)
	z.data = z.data.duplicate()
	z.data.break_gauge = 1e6
	z.plates = 0.0
	var parts: Array[bool] = []
	var cb := func(_p: Vector3, big: bool) -> void: parts.append(big)
	GameFeelManager.part_broken.connect(cb)
	var side: Vector3 = z.global_position + z.global_basis.x * 8.0
	var at: Vector3 = z.get_aim_point() + z.global_basis.x * z.body_radius()
	PlateDebris._live.clear()
	z.take_damage(z.data.max_health * 0.45, at, Vector3.ZERO, true, side, 1.0, 0.0)
	var right_gone: bool = z.limbs_lost == 2 and not z._pivots[&"Shoulder_R"].visible and z._pivots[&"Shoulder_L"].visible
	var flew: bool = PlateDebris._live.size() == 1
	var weak: bool = is_equal_approx(z.arm_power(), 1.0 - Zombie.ARM_LOSS)
	z.deactivate()
	z.activate(Vector3(-80.0, 0.0, 75.0))
	var whole: bool = z.limbs_lost == 0 and z._pivots[&"Shoulder_R"].visible and is_equal_approx(z.arm_power(), 1.0)
	GameFeelManager.part_broken.disconnect(cb)
	# El Escudero no suelta su muro: primero hay que romperlo.
	var g: Zombie = await _spawn_zombie("guard", Vector3(-60.0, 0.0, 75.0))
	g.set_physics_process(false)
	var guarded: bool = g._near_arm(side) == -1
	g.plates = 0.0
	guarded = guarded and g._near_arm(side) >= 0
	z.queue_free()
	g.queue_free()
	await _frames(2)
	_check("E17: el brazo del lado golpeado se arranca, sale volando, el enemigo pega menos y vuelve entero del pool",
		right_gone and flew and weak and whole and parts == [true] and guarded,
		"derecho %s · vuela %s · débil %s · entero %s · avisos %s · muro %s" % [right_gone, flew, weak, whole, parts, guarded])

func _test_e17_leg() -> void:
	await _e14_ready()
	var ok_z: Zombie = await _spawn_zombie("runner", Vector3(-95.0, 0.0, 40.0))
	var bad_z: Zombie = await _spawn_zombie("runner", Vector3(-65.0, 0.0, 40.0))
	for z: Zombie in [ok_z, bad_z]:
		z._leap_cd = 99.0
	bad_z.take_damage(bad_z.data.max_health * 0.5, bad_z.global_position + Vector3.UP * 0.4, Vector3.ZERO, false, gv3.global_position, 0.0, 0.0)
	var broken: bool = bad_z.limbs_lost & 4 != 0
	await _seconds(0.6)
	var v_ok: float = 0.0
	var v_bad: float = 0.0
	for i: int in 20:
		await _frames(1)
		v_ok = maxf(v_ok, Vector2(ok_z.velocity.x, ok_z.velocity.z).length())
		v_bad = maxf(v_bad, Vector2(bad_z.velocity.x, bad_z.velocity.z).length())
	await _e14_free([ok_z, bad_z])
	_check("E17: un golpe bajo rompe la pierna y el enemigo cojea más lento", broken and v_bad < v_ok * 0.8 and v_bad > 0.5,
		"pierna %s · sano %.1f m/s · cojo %.1f m/s" % [broken, v_ok, v_bad])

func _test_e17_skill_charge() -> void:
	await _e14_ready()
	var ms := _melee()
	ms._set_skill(0.0)
	ms._skill_kind = ""
	ms._skill_t = 0.0
	for i: int in 6:
		ms.note_attack("combo")
	var mono: float = ms.skill_charge
	ms._set_skill(0.0)
	ms._skill_kind = ""
	ms.special_cooldown = 5.0
	for kind: String in ["combo", "shot", "combo", "salvo", "launcher", "cannon"]:
		ms.note_attack(kind)
	var mixed: float = ms.skill_charge
	var faster: bool = ms.special_cooldown < 4.0
	GameFeelManager.report_part_break(Vector3.ZERO, true)
	var part: bool = is_equal_approx(ms.skill_charge, minf(mixed + MeleeSystem.SKILL_PART, 3.0))
	ms._set_skill(2.2)
	var step: MeleeStep = ms.data.special_step
	var plain: float = step.reach * ms.melee_reach_mult
	ms.special_cooldown = 0.0
	gv3.energy = gv3.max_energy
	ms.begin_swing(step, -1, true)
	var spent: bool = ms.spent_level == 2 and ms.skill_charge == 0.0 and is_equal_approx(ms._skill_mult, 1.5) and ms.reach(step) > plain * 1.1
	ms.end_swing(-1, false)
	ms.begin_swing(ms.data.combo[0], 0, false)
	var reset: bool = is_equal_approx(ms._skill_mult, 1.0)
	ms.end_swing(0, false)
	ms._set_skill(1.5)
	ms._skill_t = 0.05
	await _seconds(1.0)
	var fades: bool = ms.skill_charge < 1.4
	ms._set_skill(0.0)
	ms.special_cooldown = 0.0
	_check("E17: variar los golpes carga la habilidad más que repetir, arrancar piezas suma, usarla la gasta y sin pegar se pierde",
		mixed > mono * 1.8 and faster and part and spent and reset and fades,
		"repetir %.2f · variar %.2f · recarga %s · pieza %s · gasta %s · golpe normal %s · se pierde %s" % [mono, mixed, faster, part, spent, reset, fades])

func _test_e17_net_limbs() -> void:
	var s: Dictionary = NetCodec.decode(NetCodec.encode({"zombies": [{"id": 7, "state": 5, "plates": true, "broken": false, "limbs": 6}, {"id": 8, "state": 2, "broken": true}]}))
	var zs: Array = s.get("zombies", [])
	var ok: bool = zs.size() == 2 and zs[0].limbs == 6 and zs[0].state == 5 and zs[0].plates and not zs[0].broken and zs[1].limbs == 0 and zs[1].broken
	_check("E17: los miembros perdidos viajan en red sin agrandar el paquete", ok, str(zs))
