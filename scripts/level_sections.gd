class_name LevelSections
extends RefCounted

## Modular Skill-Check Ebenen stacked bottom-to-top to build the 18-Stage ~466m Mega-Tower.
## Coordinates inside each section are relative to that section's base (y = 0, negative = up).


static func build_tower_sections() -> Array[Dictionary]:
	return [
		_ebene_1_basiscamp(),
		_ebene_2_canyon_dynos(),
		_ebene_3_crumble_ruins(),
		_ebene_4_gale_ridge(),
		_ebene_5_glacier(),
		_ebene_6_honeycomb(),
		_ebene_7_foundry(),
		_ebene_8_sky_rails(),
		_ebene_9_storm_spire(),
		_ebene_10_summit(),
		_ebene_11_flooded_aqueduct(),
		_ebene_12_volcanic_forge(),
		_ebene_13_twister_canopy(),
		_ebene_14_icarus_spire(),
		_ebene_15_neon_chronos(),
		_ebene_16_abyssal_geyser(),
		_ebene_17_astral_void(),
		_ebene_18_apex_summit(),
	]


static func _ebene_1_basiscamp() -> Dictionary:
	return {
		"name": "Base Camp",
		"biome": "base_camp",
		"height": 720.0,
		"spawn_x": 0.0,
		"accent_color": Color("38bdf8"),
		"platforms": [],
		"spring_pads": [],
		"wind_zones": [],
		"bumper_pads": [],
		"birds": [],
		"bells": [
			{"pos": Vector2(120.0, -595.0), "label": "DING!", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-60.0, -135.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(60.0, -160.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-50.0, -265.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -370.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-55.0, -485.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -595.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-25.0, -710.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_2_canyon_dynos() -> Dictionary:
	return {
		"name": "Canyon Dynos",
		"biome": "canyon",
		"height": 1260.0,
		"spawn_x": 0.0,
		"accent_color": Color("a3e635"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(0.0, 0.0), "size": Vector2(140.0, 18.0)},
			{"kind": "ONE_WAY", "pos": Vector2(180.0, -760.0), "size": Vector2(124.0, 18.0)},
		],
		"spring_pads": [
			{"pos": Vector2(180.0, -774.0), "launch_vel": Vector2(-120.0, -740.0), "size": Vector2(96.0, 22.0)},
		],
		"wind_zones": [],
		"bumper_pads": [],
		"birds": [],
		"bells": [],
		"holds": [
			{"pos": Vector2(-65.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(65.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(0.0, -325.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-110.0, -420.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-30.0, -535.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(75.0, -635.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(165.0, -745.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(80.0, -1010.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-40.0, -1095.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-135.0, -1185.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-35.0, -1255.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_3_crumble_ruins() -> Dictionary:
	return {
		"name": "Crumble Ruins",
		"biome": "ruins",
		"height": 1320.0,
		"spawn_x": -20.0,
		"accent_color": Color("f87171"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(-20.0, 0.0), "size": Vector2(140.0, 18.0)},
		],
		"spring_pads": [],
		"wind_zones": [],
		"bumper_pads": [],
		"birds": [],
		"bells": [
			{"pos": Vector2(-200.0, -685.0), "label": "RUINS BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-65.0, -115.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(40.0, -210.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-60.0, -310.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(55.0, -405.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-45.0, -505.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-150.0, -595.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-140.0, -685.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-30.0, -785.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(85.0, -875.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(175.0, -975.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(70.0, -1075.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-35.0, -1175.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(35.0, -1305.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_4_gale_ridge() -> Dictionary:
	return {
		"name": "Gale Ridge",
		"biome": "gale_ridge",
		"height": 1380.0,
		"spawn_x": 20.0,
		"accent_color": Color("60a5fa"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(20.0, 0.0), "size": Vector2(140.0, 18.0)},
			{
				"kind": "SLOPE",
				"points": PackedVector2Array([
					Vector2(165.0, -240.0),
					Vector2(295.0, -340.0),
					Vector2(295.0, -200.0),
					Vector2(200.0, -175.0),
				]),
			},
			{
				"kind": "SLOPE",
				"points": PackedVector2Array([
					Vector2(-295.0, -960.0),
					Vector2(-165.0, -860.0),
					Vector2(-200.0, -795.0),
					Vector2(-295.0, -820.0),
				]),
			},
		],
		"spring_pads": [],
		"wind_zones": [
			{"pos": Vector2(0.0, -450.0), "size": Vector2(580.0, 320.0), "force": Vector2(420.0, -40.0), "period": 4.8, "duration": 2.1},
			{"pos": Vector2(0.0, -1040.0), "size": Vector2(580.0, 340.0), "force": Vector2(-440.0, 0.0), "period": 5.2, "duration": 2.3},
		],
		"bumper_pads": [],
		"birds": [],
		"bells": [
			{"pos": Vector2(180.0, -735.0), "label": "GALE BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(50.0, -115.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-55.0, -210.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-150.0, -315.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-55.0, -420.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -520.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(155.0, -620.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(115.0, -735.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(15.0, -840.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(105.0, -945.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(0.0, -1050.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-110.0, -1150.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-15.0, -1255.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(45.0, -1370.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_5_glacier() -> Dictionary:
	return {
		"name": "Glacier Overhang",
		"biome": "glacier",
		"height": 1500.0,
		"spawn_x": 40.0,
		"accent_color": Color("67e8f9"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(40.0, 0.0), "size": Vector2(140.0, 18.0)},
			{"kind": "SOLID", "pos": Vector2(125.0, -560.0), "size": Vector2(260.0, 96.0)},
			{"kind": "SOLID", "pos": Vector2(-135.0, -1060.0), "size": Vector2(250.0, 90.0)},
		],
		"spring_pads": [],
		"wind_zones": [],
		"bumper_pads": [],
		"birds": [],
		"bells": [],
		"holds": [
			{"pos": Vector2(30.0, -115.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-65.0, -210.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(-150.0, -315.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(-210.0, -430.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(-225.0, -560.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(-150.0, -675.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-35.0, -755.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(85.0, -830.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(185.0, -930.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(205.0, -1060.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(135.0, -1180.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(25.0, -1275.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(-75.0, -1380.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-15.0, -1490.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_6_honeycomb() -> Dictionary:
	return {
		"name": "Honeycomb Hive",
		"biome": "honeycomb",
		"height": 1380.0,
		"spawn_x": -15.0,
		"accent_color": Color("f59e0b"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(-15.0, 0.0), "size": Vector2(140.0, 18.0)},
		],
		"spring_pads": [],
		"wind_zones": [],
		"bumper_pads": [
			{"pos": Vector2(210.0, -340.0), "radius": 34.0, "bounce_speed": 640.0},
			{"pos": Vector2(-215.0, -760.0), "radius": 36.0, "bounce_speed": 660.0},
			{"pos": Vector2(205.0, -1100.0), "radius": 34.0, "bounce_speed": 680.0},
		],
		"birds": [],
		"bells": [
			{"pos": Vector2(155.0, -720.0), "label": "HONEY BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-45.0, -115.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -210.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.40}},
			{"pos": Vector2(-45.0, -315.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.42}},
			{"pos": Vector2(45.0, -425.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.44}},
			{"pos": Vector2(-55.0, -530.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(45.0, -630.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.42}},
			{"pos": Vector2(90.0, -720.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-20.0, -820.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.46}},
			{"pos": Vector2(-115.0, -925.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.44}},
			{"pos": Vector2(-15.0, -1030.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(75.0, -1135.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.46}},
			{"pos": Vector2(-25.0, -1245.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.42}},
			{"pos": Vector2(25.0, -1370.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_7_foundry() -> Dictionary:
	return {
		"name": "Clockwork Foundry",
		"biome": "foundry",
		"height": 1440.0,
		"spawn_x": 25.0,
		"accent_color": Color("f43f5e"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(25.0, 0.0), "size": Vector2(140.0, 18.0)},
		],
		"spring_pads": [],
		"wind_zones": [],
		"bumper_pads": [],
		"birds": [],
		"bells": [
			{"pos": Vector2(-180.0, -780.0), "label": "FOUNDRY BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(55.0, -115.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{
				"pos": Vector2(-35.0, -270.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.ORBIT,
				"extra": {"orbit_radius": 80.0, "orbit_speed": 1.35, "orbit_phase": 0.0},
			},
			{"pos": Vector2(-115.0, -430.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{
				"pos": Vector2(20.0, -560.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.ORBIT,
				"extra": {"orbit_radius": 88.0, "orbit_speed": 1.50, "orbit_phase": 1.2},
			},
			{"pos": Vector2(-35.0, -700.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-115.0, -780.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{
				"pos": Vector2(15.0, -920.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.ORBIT,
				"extra": {"orbit_radius": 92.0, "orbit_speed": 1.65, "orbit_phase": 2.1},
			},
			{
				"pos": Vector2(-75.0, -1135.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.ORBIT,
				"extra": {"orbit_radius": 82.0, "orbit_speed": 1.75, "orbit_phase": 0.7},
			},
			{"pos": Vector2(45.0, -1290.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-25.0, -1425.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_8_sky_rails() -> Dictionary:
	return {
		"name": "Sky Rails",
		"biome": "sky_rails",
		"height": 1500.0,
		"spawn_x": -25.0,
		"accent_color": Color("a78bfa"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(-25.0, 0.0), "size": Vector2(140.0, 18.0)},
			{"kind": "ONE_WAY", "pos": Vector2(-170.0, -1030.0), "size": Vector2(120.0, 18.0)},
		],
		"spring_pads": [
			{"pos": Vector2(-170.0, -1044.0), "launch_vel": Vector2(130.0, -750.0), "size": Vector2(96.0, 22.0)},
		],
		"wind_zones": [],
		"bumper_pads": [],
		"birds": [],
		"bells": [],
		"holds": [
			{"pos": Vector2(-60.0, -115.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{
				"pos": Vector2(-145.0, -225.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(260.0, 0.0), "move_speed": 1.45, "move_phase": 0.0},
			},
			{
				"pos": Vector2(160.0, -355.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(-270.0, 0.0), "move_speed": 1.55, "move_phase": 0.0},
			},
			{"pos": Vector2(-155.0, -475.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{
				"pos": Vector2(-105.0, -575.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(220.0, -135.0), "move_speed": 1.60, "move_phase": 0.8},
			},
			{"pos": Vector2(165.0, -815.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{
				"pos": Vector2(125.0, -915.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(-240.0, -90.0), "move_speed": 1.70, "move_phase": 1.6},
			},
			{"pos": Vector2(-155.0, -1025.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-65.0, -1290.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{
				"pos": Vector2(55.0, -1355.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(-90.0, -130.0), "move_speed": 1.65, "move_phase": 0.4},
			},
			{"pos": Vector2(20.0, -1495.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_9_storm_spire() -> Dictionary:
	return {
		"name": "Storm Spire",
		"biome": "storm_spire",
		"height": 1560.0,
		"spawn_x": 20.0,
		"accent_color": Color("38bdf8"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(20.0, 0.0), "size": Vector2(140.0, 18.0)},
		],
		"spring_pads": [],
		"wind_zones": [
			{"pos": Vector2(0.0, -490.0), "size": Vector2(560.0, 340.0), "force": Vector2(-460.0, -35.0), "period": 4.4, "duration": 2.0},
			{"pos": Vector2(0.0, -1220.0), "size": Vector2(560.0, 340.0), "force": Vector2(460.0, -30.0), "period": 4.2, "duration": 2.0},
		],
		"bumper_pads": [
			{"pos": Vector2(200.0, -560.0), "radius": 34.0, "bounce_speed": 690.0},
			{"pos": Vector2(-200.0, -1140.0), "radius": 34.0, "bounce_speed": 700.0},
		],
		"birds": [
			{"pos": Vector2(-190.0, -340.0), "patrol_offset": Vector2(380.0, -25.0), "speed": 1.35, "knockback_speed": 520.0},
			{"pos": Vector2(180.0, -960.0), "patrol_offset": Vector2(-360.0, 20.0), "speed": 1.55, "knockback_speed": 560.0},
		],
		"bells": [
			{"pos": Vector2(-170.0, -815.0), "label": "STORM BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(45.0, -115.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-55.0, -215.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(45.0, -320.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-65.0, -425.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(25.0, -535.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-75.0, -640.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(-15.0, -735.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-105.0, -815.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(0.0, -920.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(100.0, -1025.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(5.0, -1135.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(-95.0, -1240.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(5.0, -1345.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(85.0, -1450.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(-10.0, -1550.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_10_summit() -> Dictionary:
	return {
		"name": "Summit Gauntlet",
		"biome": "summit",
		"height": 1560.0,
		"spawn_x": -10.0,
		"accent_color": Color("fbbf24"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(-10.0, 0.0), "size": Vector2(140.0, 18.0)},
			{"kind": "ONE_WAY", "pos": Vector2(150.0, -1040.0), "size": Vector2(118.0, 18.0)},
		],
		"spring_pads": [
			{"pos": Vector2(150.0, -1054.0), "launch_vel": Vector2(-120.0, -760.0), "size": Vector2(96.0, 22.0)},
		],
		"wind_zones": [],
		"bumper_pads": [],
		"birds": [
			{"pos": Vector2(-165.0, -725.0), "patrol_offset": Vector2(330.0, -20.0), "speed": 1.65, "knockback_speed": 580.0},
		],
		"bells": [
			{"pos": Vector2(115.0, -1520.0), "label": "ACT I GATE", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-45.0, -115.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -215.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.44}},
			{
				"pos": Vector2(-40.0, -365.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.ORBIT,
				"extra": {"orbit_radius": 82.0, "orbit_speed": 1.55, "orbit_phase": 0.4},
			},
			{"pos": Vector2(-115.0, -525.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{
				"pos": Vector2(-95.0, -635.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(210.0, -85.0), "move_speed": 1.70, "move_phase": 0.3},
			},
			{"pos": Vector2(65.0, -825.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.42}},
			{"pos": Vector2(140.0, -935.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(135.0, -1030.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(45.0, -1295.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-60.0, -1385.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {}},
			{"pos": Vector2(35.0, -1480.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.38}},
			{"pos": Vector2(45.0, -1555.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-40.0, -1565.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_11_flooded_aqueduct() -> Dictionary:
	return {
		"name": "Flooded Aqueduct",
		"biome": "aqueduct",
		"height": 1680.0,
		"spawn_x": 0.0,
		"accent_color": Color("06b6d4"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(0.0, 0.0), "size": Vector2(150.0, 18.0)},
			{"kind": "SOLID", "pos": Vector2(-115.0, -455.0), "size": Vector2(180.0, 44.0)},
			{"kind": "SOLID", "pos": Vector2(115.0, -640.0), "size": Vector2(180.0, 44.0)},
		],
		"spring_pads": [],
		"wind_zones": [],
		"water_zones": [
			{"pos": Vector2(0.0, -490.0), "size": Vector2(460.0, 620.0), "current": Vector2(0.0, 55.0), "water_gravity": 140.0, "is_bubble": false},
			{"pos": Vector2(0.0, -1380.0), "size": Vector2(430.0, 420.0), "current": Vector2(-150.0, 75.0), "water_gravity": 145.0, "is_bubble": false},
		],
		"bumper_pads": [
			{"pos": Vector2(95.0, -415.0), "radius": 30.0, "bounce_speed": 540.0},
			{"pos": Vector2(-95.0, -685.0), "radius": 30.0, "bounce_speed": 560.0},
			{"pos": Vector2(-120.0, -1395.0), "radius": 32.0, "bounce_speed": 580.0},
		],
		"birds": [],
		"bells": [
			{"pos": Vector2(-185.0, -1135.0), "label": "AQUEDUCT BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(0.0, -210.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(45.0, -780.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(0.0, -905.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {"crumble_duration": 0.95}},
			{"pos": Vector2(-105.0, -1015.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(-115.0, -1135.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-45.0, -1195.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(75.0, -1565.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(-35.0, -1675.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(45.0, -1675.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {"crumble_duration": 0.95}},
		],
	}


static func _ebene_12_volcanic_forge() -> Dictionary:
	return {
		"name": "Volcanic Forge",
		"biome": "volcano",
		"height": 1740.0,
		"spawn_x": 0.0,
		"accent_color": Color("f97316"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(0.0, 0.0), "size": Vector2(150.0, 18.0)},
			{"kind": "SOLID", "pos": Vector2(140.0, -760.0), "size": Vector2(210.0, 72.0)},
		],
		"spring_pads": [],
		"wind_zones": [],
		"bumper_pads": [
			{"pos": Vector2(185.0, -1410.0), "radius": 34.0, "bounce_speed": 690.0},
			{"pos": Vector2(-180.0, -1480.0), "radius": 34.0, "bounce_speed": 690.0},
		],
		"birds": [],
		"bells": [
			{"pos": Vector2(115.0, -960.0), "label": "FORGE BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-50.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(50.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-65.0, -225.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.HOT, "extra": {"hot_burn_duration": 0.78}},
			{"pos": Vector2(55.0, -335.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {"crumble_duration": 0.90}},
			{"pos": Vector2(-60.0, -440.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.HOT, "extra": {"hot_burn_duration": 0.74}},
			{"pos": Vector2(15.0, -545.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {"crumble_duration": 0.90}},
			{"pos": Vector2(-10.0, -645.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.SLINGSHOT, "extra": {"slingshot_power": 7.6}},
			{"pos": Vector2(-20.0, -960.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -960.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-105.0, -1075.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.HOT, "extra": {"hot_burn_duration": 0.74}},
			{
				"pos": Vector2(-10.0, -1185.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.ORBIT,
				"extra": {"orbit_radius": 78.0, "orbit_speed": 1.65, "orbit_phase": 0.3},
			},
			{"pos": Vector2(95.0, -1295.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.SLINGSHOT, "extra": {"slingshot_power": 7.6}},
			{"pos": Vector2(-55.0, -1590.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.HOT, "extra": {"hot_burn_duration": 0.80}},
			{"pos": Vector2(15.0, -1730.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_13_twister_canopy() -> Dictionary:
	return {
		"name": "Twister Canopy",
		"biome": "canopy",
		"height": 1740.0,
		"spawn_x": 0.0,
		"accent_color": Color("22c55e"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(0.0, 0.0), "size": Vector2(150.0, 18.0)},
		],
		"spring_pads": [],
		"wind_zones": [],
		"bumper_pads": [],
		"swing_ropes": [
			{"pos": Vector2(20.0, -780.0), "length": 145.0, "max_angle": 1.25, "grab_radius": 32.0},
			{"pos": Vector2(-10.0, -1425.0), "length": 150.0, "max_angle": 1.25, "grab_radius": 32.0},
		],
		"birds": [
			{"pos": Vector2(-150.0, -1035.0), "patrol_offset": Vector2(300.0, -15.0), "speed": 1.55, "knockback_speed": 540.0},
		],
		"bells": [
			{"pos": Vector2(215.0, -860.0), "label": "CANOPY BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-50.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(30.0, -215.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.LEFT_ONLY, "extra": {}},
			{"pos": Vector2(-35.0, -320.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.RIGHT_ONLY, "extra": {}},
			{"pos": Vector2(35.0, -425.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.LEFT_ONLY, "extra": {}},
			{"pos": Vector2(-45.0, -530.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.RIGHT_ONLY, "extra": {}},
			{"pos": Vector2(-100.0, -625.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(155.0, -780.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(155.0, -860.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(65.0, -965.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.STICKY, "extra": {"sticky_release_delay": 0.42}},
			{"pos": Vector2(-35.0, -1075.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.LEFT_ONLY, "extra": {}},
			{"pos": Vector2(35.0, -1180.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.RIGHT_ONLY, "extra": {}},
			{"pos": Vector2(105.0, -1280.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-145.0, -1425.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-75.0, -1540.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.LEFT_ONLY, "extra": {}},
			{"pos": Vector2(35.0, -1635.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.RIGHT_ONLY, "extra": {}},
			{"pos": Vector2(0.0, -1730.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_14_icarus_spire() -> Dictionary:
	return {
		"name": "Icarus Spire",
		"biome": "icarus",
		"height": 1860.0,
		"spawn_x": 0.0,
		"accent_color": Color("fbbf24"),
		"wings_allowed": true,
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(0.0, 0.0), "size": Vector2(155.0, 18.0)},
			{"kind": "SOLID", "pos": Vector2(155.0, -390.0), "size": Vector2(140.0, 56.0)},
			{"kind": "SOLID", "pos": Vector2(-155.0, -1240.0), "size": Vector2(140.0, 56.0)},
		],
		"spring_pads": [],
		"wind_zones": [],
		"wing_pickups": [
			{"pos": Vector2(0.0, -55.0), "max_stamina": 100.0},
			{"pos": Vector2(-115.0, -1000.0), "max_stamina": 100.0},
		],
		"thermal_zones": [
			{"pos": Vector2(-95.0, -390.0), "size": Vector2(190.0, 540.0), "updraft_force": 580.0, "glide_bonus": 1.85},
			{"pos": Vector2(110.0, -1330.0), "size": Vector2(200.0, 580.0), "updraft_force": 600.0, "glide_bonus": 1.90},
		],
		"bumper_pads": [],
		"birds": [
			{"pos": Vector2(-165.0, -820.0), "patrol_offset": Vector2(330.0, -25.0), "speed": 1.45, "knockback_speed": 500.0},
			{"pos": Vector2(170.0, -1520.0), "patrol_offset": Vector2(-340.0, 15.0), "speed": 1.65, "knockback_speed": 520.0},
		],
		"bells": [
			{"pos": Vector2(-180.0, -940.0), "label": "ICARUS BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-95.0, -380.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(95.0, -660.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-115.0, -940.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(95.0, -1220.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(95.0, -1540.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(0.0, -1680.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-35.0, -1850.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(40.0, -1850.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_15_neon_chronos() -> Dictionary:
	return {
		"name": "Neon Chronos",
		"biome": "chronos",
		"height": 1740.0,
		"spawn_x": 0.0,
		"accent_color": Color("e879f9"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(0.0, 0.0), "size": Vector2(150.0, 18.0)},
		],
		"spring_pads": [],
		"wind_zones": [],
		"laser_gates": [
			{"start": Vector2(-220.0, -470.0), "end": Vector2(220.0, -470.0), "period": 3.2, "on_duration": 1.10, "phase": 0.0, "knockback": 560.0},
			{"start": Vector2(-220.0, -1120.0), "end": Vector2(220.0, -1120.0), "period": 3.0, "on_duration": 1.15, "phase": 0.45, "knockback": 580.0},
			{"start": Vector2(-220.0, -1480.0), "end": Vector2(220.0, -1480.0), "period": 2.8, "on_duration": 1.10, "phase": 0.25, "knockback": 600.0},
		],
		"bumper_pads": [],
		"birds": [],
		"bells": [
			{"pos": Vector2(165.0, -860.0), "label": "CHRONOS BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-60.0, -230.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.PHASE, "extra": {"phase_group": 0, "phase_period": 3.4, "phase_duty": 0.56}},
			{"pos": Vector2(55.0, -345.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.PHASE, "extra": {"phase_group": 1, "phase_period": 3.4, "phase_duty": 0.56}},
			{"pos": Vector2(-55.0, -545.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.PHASE, "extra": {"phase_group": 0, "phase_period": 3.4, "phase_duty": 0.56}},
			{"pos": Vector2(35.0, -675.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.PHASE, "extra": {"phase_group": 1, "phase_period": 3.4, "phase_duty": 0.56}},
			{"pos": Vector2(95.0, -810.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(105.0, -860.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{
				"pos": Vector2(-30.0, -985.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(130.0, -240.0), "move_speed": 1.65, "move_phase": 0.2},
			},
			{"pos": Vector2(85.0, -1355.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.PHASE, "extra": {"phase_group": 0, "phase_period": 3.0, "phase_duty": 0.56}},
			{"pos": Vector2(-45.0, -1565.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.PHASE, "extra": {"phase_group": 1, "phase_period": 3.0, "phase_duty": 0.56}},
			{"pos": Vector2(-40.0, -1730.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(40.0, -1730.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_16_abyssal_geyser() -> Dictionary:
	return {
		"name": "Abyssal Geyser",
		"biome": "geyser",
		"height": 1860.0,
		"spawn_x": 0.0,
		"accent_color": Color("2dd4bf"),
		"wings_allowed": true,
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(0.0, 0.0), "size": Vector2(155.0, 18.0)},
		],
		"spring_pads": [],
		"wind_zones": [
			{"pos": Vector2(0.0, -790.0), "size": Vector2(540.0, 220.0), "force": Vector2(-430.0, -30.0), "period": 4.2, "duration": 1.9},
		],
		"water_zones": [
			{"pos": Vector2(45.0, -560.0), "size": Vector2(260.0, 260.0), "current": Vector2(85.0, 45.0), "water_gravity": 135.0, "is_bubble": true},
			{"pos": Vector2(80.0, -1240.0), "size": Vector2(270.0, 270.0), "current": Vector2(-115.0, 55.0), "water_gravity": 140.0, "is_bubble": true},
		],
		"wing_pickups": [
			{"pos": Vector2(0.0, -55.0), "max_stamina": 100.0},
			{"pos": Vector2(-125.0, -1000.0), "max_stamina": 100.0},
		],
		"thermal_zones": [
			{"pos": Vector2(-90.0, -290.0), "size": Vector2(180.0, 320.0), "updraft_force": 560.0, "glide_bonus": 1.85},
			{"pos": Vector2(-75.0, -1580.0), "size": Vector2(190.0, 420.0), "updraft_force": 610.0, "glide_bonus": 1.90},
		],
		"bumper_pads": [
			{"pos": Vector2(185.0, -1240.0), "radius": 32.0, "bounce_speed": 620.0},
		],
		"birds": [
			{"pos": Vector2(-175.0, -1550.0), "patrol_offset": Vector2(350.0, -20.0), "speed": 1.65, "knockback_speed": 540.0},
		],
		"bells": [
			{"pos": Vector2(-190.0, -940.0), "label": "GEYSER BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-90.0, -320.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-125.0, -940.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(0.0, -1490.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE, "extra": {"crumble_duration": 0.90}},
			{"pos": Vector2(-75.0, -1665.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-35.0, -1850.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(40.0, -1850.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_17_astral_void() -> Dictionary:
	return {
		"name": "Astral Void",
		"biome": "astral",
		"height": 1740.0,
		"spawn_x": 0.0,
		"accent_color": Color("818cf8"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(0.0, 0.0), "size": Vector2(150.0, 18.0)},
		],
		"spring_pads": [],
		"wind_zones": [],
		"gravity_zones": [
			{"pos": Vector2(0.0, -870.0), "size": Vector2(920.0, 1740.0), "gravity_scale": 0.18, "air_drag": 0.18},
		],
		"laser_gates": [
			{"start": Vector2(-210.0, -1380.0), "end": Vector2(210.0, -1380.0), "period": 3.0, "on_duration": 1.10, "phase": 0.15, "knockback": 540.0},
		],
		"bumper_pads": [
			{"pos": Vector2(215.0, -490.0), "radius": 36.0, "bounce_speed": 650.0},
			{"pos": Vector2(-215.0, -1120.0), "radius": 36.0, "bounce_speed": 660.0},
		],
		"birds": [],
		"bells": [
			{"pos": Vector2(-175.0, -880.0), "label": "ASTRAL BELL", "is_checkpoint": true},
		],
		"holds": [
			{"pos": Vector2(-55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{
				"pos": Vector2(-15.0, -325.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.ORBIT,
				"extra": {"orbit_radius": 88.0, "orbit_speed": 1.45, "orbit_phase": 0.0},
			},
			{"pos": Vector2(0.0, -470.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{
				"pos": Vector2(-75.0, -585.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.COUNTERWEIGHT,
				"extra": {"pair_id": "s17_cw_1", "cw_travel": 115.0},
			},
			{
				"pos": Vector2(75.0, -645.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.COUNTERWEIGHT,
				"extra": {"pair_id": "s17_cw_1", "cw_travel": 115.0},
			},
			{"pos": Vector2(-85.0, -880.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{
				"pos": Vector2(75.0, -1045.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.COUNTERWEIGHT,
				"extra": {"pair_id": "s17_cw_2", "cw_travel": 115.0},
			},
			{
				"pos": Vector2(-75.0, -1115.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.COUNTERWEIGHT,
				"extra": {"pair_id": "s17_cw_2", "cw_travel": 115.0},
			},
			{
				"pos": Vector2(15.0, -1535.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.ORBIT,
				"extra": {"orbit_radius": 92.0, "orbit_speed": 1.70, "orbit_phase": 1.1},
			},
			{"pos": Vector2(0.0, -1730.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}


static func _ebene_18_apex_summit() -> Dictionary:
	return {
		"name": "The Apex",
		"biome": "apex",
		"height": 1980.0,
		"spawn_x": 0.0,
		"accent_color": Color("fde047"),
		"wings_allowed": true,
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(0.0, 0.0), "size": Vector2(155.0, 18.0)},
		],
		"spring_pads": [],
		"wind_zones": [
			{"pos": Vector2(0.0, -1280.0), "size": Vector2(540.0, 220.0), "force": Vector2(460.0, -35.0), "period": 3.9, "duration": 1.85},
		],
		"water_zones": [
			{"pos": Vector2(0.0, -780.0), "size": Vector2(280.0, 280.0), "current": Vector2(0.0, 65.0), "water_gravity": 140.0, "is_bubble": true},
		],
		"wing_pickups": [
			{"pos": Vector2(-65.0, -1100.0), "max_stamina": 100.0, "valid_y_min": -1660.0, "valid_y_max": -920.0},
		],
		"thermal_zones": [
			{"pos": Vector2(95.0, -1340.0), "size": Vector2(190.0, 440.0), "updraft_force": 600.0, "glide_bonus": 1.90},
		],
		"laser_gates": [
			{"start": Vector2(-210.0, -1410.0), "end": Vector2(210.0, -1410.0), "period": 2.9, "on_duration": 1.05, "phase": 0.35, "knockback": 600.0},
		],
		"bumper_pads": [
			{"pos": Vector2(-200.0, -780.0), "radius": 32.0, "bounce_speed": 650.0},
			{"pos": Vector2(200.0, -780.0), "radius": 32.0, "bounce_speed": 650.0},
		],
		"birds": [
			{"pos": Vector2(-175.0, -1250.0), "patrol_offset": Vector2(350.0, -25.0), "speed": 1.75, "knockback_speed": 560.0},
		],
		"bells": [
			{"pos": Vector2(-145.0, -1040.0), "label": "APEX GATE", "is_checkpoint": true},
			{"pos": Vector2(120.0, -1935.0), "label": "APEX CROWN", "is_checkpoint": false},
		],
		"holds": [
			{"pos": Vector2(-55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(55.0, -110.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(45.0, -215.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.LEFT_ONLY, "extra": {}},
			{"pos": Vector2(-55.0, -320.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.RIGHT_ONLY, "extra": {}},
			{"pos": Vector2(20.0, -400.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.HOT, "extra": {"hot_burn_duration": 0.72}},
			{"pos": Vector2(0.0, -470.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.SLINGSHOT, "extra": {"slingshot_power": 7.8}},
			{"pos": Vector2(-65.0, -1040.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(95.0, -1320.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(0.0, -1580.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(-75.0, -1680.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.PHASE, "extra": {"phase_group": 0, "phase_period": 2.9, "phase_duty": 0.56}},
			{
				"pos": Vector2(30.0, -1775.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.ORBIT,
				"extra": {"orbit_radius": 72.0, "orbit_speed": 1.85, "orbit_phase": 0.5},
			},
			{"pos": Vector2(75.0, -1870.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.ICE, "extra": {}},
			{"pos": Vector2(-20.0, -1920.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.CRUMBLE, "extra": {"crumble_duration": 0.85}},
			{"pos": Vector2(-45.0, -1975.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
			{"pos": Vector2(45.0, -1975.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL, "extra": {}},
		],
	}
