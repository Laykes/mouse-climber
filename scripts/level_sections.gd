class_name LevelSections
extends RefCounted

## Modular Skill-Check Ebenen stacked bottom-to-top to build the climbing tower.
## Coordinates inside each section are relative to that section's base (y = 0, negative = up).


static func build_tower_sections() -> Array[Dictionary]:
	return [
		_ebene_1_basiscamp(),
		_ebene_2_dyno(),
		_ebene_3_crumble(),
		_ebene_4_ice_overhang(),
		_ebene_5_moving_rails(),
		_ebene_6_finale(),
	]


static func _ebene_1_basiscamp() -> Dictionary:
	return {
		"name": "Base Camp",
		"height": 660.0,
		"spawn_x": 0.0,
		"accent_color": Color("38bdf8"),
		"platforms": [],
		"spring_pads": [],
		"holds": [
			{"pos": Vector2(-60.0, -135.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(60.0, -160.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-45.0, -265.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(55.0, -365.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-55.0, -470.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(50.0, -565.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-35.0, -665.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
		],
	}


static func _ebene_2_dyno() -> Dictionary:
	return {
		"name": "Momentum & Dyno",
		"height": 720.0,
		"spawn_x": 0.0,
		"accent_color": Color("a3e635"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(0.0, 0.0), "size": Vector2(280.0, 20.0)},
			{"kind": "ONE_WAY", "pos": Vector2(180.0, -520.0), "size": Vector2(124.0, 18.0)},
		],
		"spring_pads": [
			{"pos": Vector2(180.0, -534.0), "launch_vel": Vector2(-115.0, -720.0), "size": Vector2(96.0, 22.0)},
		],
		"holds": [
			{"pos": Vector2(-65.0, -120.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(65.0, -120.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(0.0, -345.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-125.0, -395.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(85.0, -490.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(175.0, -515.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(90.0, -625.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-30.0, -725.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
		],
	}


static func _ebene_3_crumble() -> Dictionary:
	return {
		"name": "Crumble Wall",
		"height": 720.0,
		"spawn_x": -10.0,
		"accent_color": Color("f87171"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(-10.0, 0.0), "size": Vector2(280.0, 20.0)},
		],
		"spring_pads": [],
		"holds": [
			{"pos": Vector2(-70.0, -125.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(45.0, -205.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.CRUMBLE},
			{"pos": Vector2(-65.0, -295.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE},
			{"pos": Vector2(-175.0, -370.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-60.0, -455.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE},
			{"pos": Vector2(65.0, -535.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.CRUMBLE},
			{"pos": Vector2(-25.0, -625.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE},
			{"pos": Vector2(55.0, -725.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
		],
	}


static func _ebene_4_ice_overhang() -> Dictionary:
	return {
		"name": "Ice & Overhang",
		"height": 840.0,
		"spawn_x": 30.0,
		"accent_color": Color("67e8f9"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(30.0, 0.0), "size": Vector2(280.0, 20.0)},
			{
				"kind": "SLOPE",
				"points": PackedVector2Array([
					Vector2(90.0, -180.0),
					Vector2(320.0, -280.0),
					Vector2(320.0, -135.0),
					Vector2(145.0, -105.0),
				]),
			},
			{"kind": "SOLID", "pos": Vector2(145.0, -415.0), "size": Vector2(300.0, 90.0)},
		],
		"spring_pads": [],
		"holds": [
			{"pos": Vector2(0.0, -125.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-95.0, -205.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE},
			{"pos": Vector2(-185.0, -295.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.ICE},
			{"pos": Vector2(-225.0, -405.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE},
			{"pos": Vector2(-150.0, -505.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-25.0, -545.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(95.0, -610.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE},
			{"pos": Vector2(10.0, -715.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-65.0, -830.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
		],
	}


static func _ebene_5_moving_rails() -> Dictionary:
	return {
		"name": "Rail Parkour",
		"height": 840.0,
		"spawn_x": -40.0,
		"accent_color": Color("a78bfa"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(-40.0, 0.0), "size": Vector2(280.0, 20.0)},
		],
		"spring_pads": [],
		"holds": [
			{"pos": Vector2(-80.0, -125.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{
				"pos": Vector2(-160.0, -225.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(240.0, 0.0), "move_speed": 1.45, "move_phase": 0.0},
			},
			{"pos": Vector2(110.0, -335.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.NORMAL},
			{
				"pos": Vector2(160.0, -415.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(0.0, -165.0), "move_speed": 1.6, "move_phase": 0.6},
			},
			{"pos": Vector2(45.0, -605.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE},
			{
				"pos": Vector2(-55.0, -695.0),
				"size": ClimbHold.HoldSize.JUG,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(-110.0, -65.0), "move_speed": 1.7, "move_phase": 1.2},
			},
			{"pos": Vector2(-105.0, -835.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
		],
	}


static func _ebene_6_finale() -> Dictionary:
	return {
		"name": "Summit Gauntlet",
		"height": 780.0,
		"spawn_x": -80.0,
		"accent_color": Color("fbbf24"),
		"platforms": [
			{"kind": "ONE_WAY", "pos": Vector2(-80.0, 0.0), "size": Vector2(280.0, 20.0)},
			{"kind": "ONE_WAY", "pos": Vector2(-145.0, -455.0), "size": Vector2(115.0, 18.0)},
		],
		"spring_pads": [
			{"pos": Vector2(-145.0, -469.0), "launch_vel": Vector2(125.0, -720.0), "size": Vector2(96.0, 22.0)},
		],
		"holds": [
			{"pos": Vector2(-110.0, -125.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-15.0, -205.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.ICE},
			{"pos": Vector2(100.0, -275.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE},
			{
				"pos": Vector2(165.0, -355.0),
				"size": ClimbHold.HoldSize.EDGE,
				"type": ClimbHold.HoldType.MOVING,
				"extra": {"move_offset": Vector2(-180.0, -40.0), "move_speed": 1.75, "move_phase": 0.4},
			},
			{"pos": Vector2(-100.0, -445.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-140.0, -565.0), "size": ClimbHold.HoldSize.CRIMP, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-10.0, -665.0), "size": ClimbHold.HoldSize.EDGE, "type": ClimbHold.HoldType.CRUMBLE},
			{"pos": Vector2(75.0, -745.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
			{"pos": Vector2(-20.0, -785.0), "size": ClimbHold.HoldSize.JUG, "type": ClimbHold.HoldType.NORMAL},
		],
	}
