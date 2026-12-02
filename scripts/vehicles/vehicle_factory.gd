class_name VehicleFactory
extends RefCounted


static func spawn_vehicle(preset_id: String, world_pos: Vector3, heading_dir: Vector3 = Vector3.FORWARD) -> BaseVehicle:
	var cfg := VehicleConfig.get_preset(preset_id)
	var v := BaseVehicle.new()
	v.name = "Vehicle_%s" % preset_id
	v.config_id = cfg["id"]
	v.display_name = cfg["display_name"]
	v.is_police = cfg["is_police"]
	v.mass = cfg["mass"]
	v.base_engine_force = cfg["engine_force"]
	v.base_brake_force = cfg["brake_force"]
	v.max_speed_kmh = cfg["max_speed_kmh"]
	v.max_steer_angle = cfg["max_steer"]
	v.base_grip = cfg["grip"]
	v.drift_grip = cfg["drift_grip"]

	v.collision_layer = 4 # Layer 3 (Vehicles)
	v.collision_mask = 1 | 2 | 4 | 8 # World, Player, Vehicles, Pedestrians
	v.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	v.center_of_mass = Vector3(0.0, -0.35, 0.0)
	v.linear_damp = 0.08
	v.angular_damp = 0.45

	var bsize: Vector3 = cfg["body_size"]
	v.body_half_width = bsize.x * 0.5
	var csize: Vector3 = cfg["cabin_size"]
	var coffset: Vector3 = cfg["cabin_offset"]
	var colors: Array = cfg["colors"]
	var paint_color: Color = colors[randi() % colors.size()]

	var paint_mat := StandardMaterial3D.new()
	paint_mat.albedo_color = paint_color
	paint_mat.roughness = 0.28 if cfg["style"] != "gelik" else 0.55
	paint_mat.metallic = 0.35 if cfg["style"] != "bus" else 0.15
	v.paint_material = paint_mat

	var glass_mat := MaterialPalette.get_mat("car_glass_tint", Color(0.07, 0.09, 0.12), 0.12, 0.55)
	var trim_mat := MaterialPalette.get_mat("car_trim", Color(0.12, 0.12, 0.14), 0.7)
	var tire_mat := MaterialPalette.get_mat("car_tire", Color(0.09, 0.09, 0.10), 0.92)
	var rim_mat := MaterialPalette.get_mat("car_rim", Color(0.76, 0.78, 0.82), 0.25, 0.8)
	var plate_white := MaterialPalette.get_mat("kz_plate_white", Color(0.95, 0.96, 0.98), 0.35)
	var plate_blue := MaterialPalette.get_mat("kz_plate_blue", Color(0.14, 0.62, 0.86), 0.30)

	# Main collision box
	var col := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(bsize.x, bsize.y + csize.y * 0.65, bsize.z)
	col.shape = box_shape
	col.position = Vector3(0.0, bsize.y * 0.5 + 0.15, 0.0)
	v.add_child(col)

	# Visual chassis
	var body_y := bsize.y * 0.5 + 0.05
	_add_part(v, bsize, Vector3(0.0, body_y, 0.0), paint_mat)

	# Cabin / windows depending on style
	var style: String = cfg["style"]
	if style == "bus":
		# White upper band + dark panoramic glass band + AC roof pods
		var white_mat := MaterialPalette.get_mat("bus_white", Color(0.95, 0.96, 0.98), 0.35)
		_add_part(v, Vector3(bsize.x + 0.02, 0.55, bsize.z + 0.02), Vector3(0.0, body_y + bsize.y * 0.38, 0.0), white_mat)
		_add_part(v, csize, Vector3(0.0, body_y + 0.25, 0.1), glass_mat)
		_add_part(v, Vector3(1.5, 0.32, 3.2), Vector3(0.0, body_y + bsize.y * 0.5 + 0.16, 0.2), white_mat)
	else:
		_add_part(v, csize, Vector3(coffset.x, body_y + coffset.y, coffset.z), glass_mat)
		# Roof cap in body paint
		_add_part(v, Vector3(csize.x - 0.10, 0.10, csize.z - 0.16), Vector3(coffset.x, body_y + coffset.y + csize.y * 0.5 + 0.03, coffset.z), paint_mat)
		# Side mirrors
		for mside: float in [-1.0, 1.0]:
			_add_part(v, Vector3(0.22, 0.12, 0.16), Vector3(mside * (bsize.x * 0.5 + 0.09), body_y + bsize.y * 0.48, coffset.z + csize.z * 0.34), paint_mat)
		# Front grille & bumpers (+Z is front!)
		_add_part(v, Vector3(bsize.x * 0.62, bsize.y * 0.45, 0.12), Vector3(0.0, body_y - 0.05, bsize.z * 0.5 + 0.02), trim_mat)
		_add_part(v, Vector3(bsize.x + 0.04, 0.22, 0.18), Vector3(0.0, body_y - bsize.y * 0.32, bsize.z * 0.5 + 0.04), trim_mat)
		_add_part(v, Vector3(bsize.x + 0.04, 0.22, 0.18), Vector3(0.0, body_y - bsize.y * 0.32, -bsize.z * 0.5 - 0.04), trim_mat)

	# Kazakh license plates (02 Almaty!) on front & rear bumpers
	var plate_y := body_y - bsize.y * 0.22 if style != "bus" else body_y - bsize.y * 0.40
	for z_sign: float in [1.0, -1.0]:
		var pz := z_sign * (bsize.z * 0.5 + 0.14)
		_add_part(v, Vector3(0.56, 0.14, 0.03), Vector3(0.0, plate_y, pz), plate_white)
		_add_part(v, Vector3(0.11, 0.14, 0.036), Vector3(0.22 * z_sign, plate_y, pz), plate_blue)

	# Nitro exhaust glow mesh at rear (-Z), toggled during Shift boost
	var nitro_mat := MaterialPalette.get_always_emissive_mat("nitro_flame", Color(0.25, 0.78, 1.0), 4.2)
	var nitro_flame := _add_part(v, Vector3(0.32, 0.18, 0.85), Vector3(0.0, body_y - bsize.y * 0.32, -bsize.z * 0.5 - 0.52), nitro_mat)
	nitro_flame.visible = false
	v.nitro_flame_mesh = nitro_flame

	# Gelik signature rear spare wheel
	if style == "gelik":
		var spare := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.42
		cyl.bottom_radius = 0.42
		cyl.height = 0.26
		cyl.radial_segments = 12
		spare.mesh = cyl
		spare.material_override = tire_mat
		spare.position = Vector3(0.0, body_y + 0.35, -bsize.z * 0.5 - 0.14)
		spare.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		v.add_child(spare)

	# Police livery stripes + flashing lightbar ("Жол Полициясы")
	if style == "police":
		var blue_mat := MaterialPalette.get_mat("police_blue", Color(0.08, 0.32, 0.85), 0.3)
		var yellow_mat := MaterialPalette.get_mat("police_yellow", Color(0.98, 0.82, 0.14), 0.3)
		_add_part(v, Vector3(bsize.x + 0.04, 0.20, bsize.z * 0.88), Vector3(0.0, body_y + 0.04, 0.0), blue_mat)
		_add_part(v, Vector3(bsize.x + 0.05, 0.07, bsize.z * 0.88), Vector3(0.0, body_y - 0.08, 0.0), yellow_mat)
		_add_part(v, Vector3(bsize.x * 0.72, 0.06, 0.95), Vector3(0.0, body_y + bsize.y * 0.5 + 0.02, 1.35), blue_mat)

		var bar_y := body_y + coffset.y + csize.y * 0.5 + 0.17
		_add_part(v, Vector3(1.18, 0.12, 0.28), Vector3(0.0, bar_y - 0.03, coffset.z + 0.1), trim_mat)
		v.siren_red_mesh = _add_part(v, Vector3(0.46, 0.16, 0.24), Vector3(0.28, bar_y + 0.04, coffset.z + 0.1), MaterialPalette.get_mat("siren_r_off", Color(0.45, 0.08, 0.08), 0.3))
		v.siren_blue_mesh = _add_part(v, Vector3(0.46, 0.16, 0.24), Vector3(-0.28, bar_y + 0.04, coffset.z + 0.1), MaterialPalette.get_mat("siren_b_off", Color(0.08, 0.14, 0.45), 0.3))

		var omni := OmniLight3D.new()
		omni.position = Vector3(0.0, bar_y + 0.45, coffset.z + 0.1)
		omni.omni_range = 16.0
		omni.light_energy = 2.6
		omni.visible = false
		v.add_child(omni)
		v.siren_light = omni

	# Headlights (+Z) and Taillights (-Z)
	var light_y := body_y + (0.02 if style != "bus" else -bsize.y * 0.34)
	for side: float in [-1.0, 1.0]:
		var hl := _add_part(v, Vector3(0.36, 0.16, 0.08), Vector3(side * (bsize.x * 0.36), light_y, bsize.z * 0.5 + 0.03), MaterialPalette.get_mat("car_headlight_off", Color(0.85, 0.86, 0.88), 0.25))
		v.headlight_meshes.append(hl)
		var tl := _add_part(v, Vector3(0.42, 0.15, 0.08), Vector3(side * (bsize.x * 0.35), light_y, -bsize.z * 0.5 - 0.03), MaterialPalette.get_always_emissive_mat("car_tail_idle", Color(0.75, 0.08, 0.08), 1.1))
		v.taillight_meshes.append(tl)

	# Nighttime SpotLight3D headlight beam (enabled only when player drives at night)
	var spot := SpotLight3D.new()
	spot.position = Vector3(0.0, light_y + 0.18, bsize.z * 0.5 + 0.25)
	spot.rotation_degrees = Vector3(-6.0, 180.0, 0.0) # SpotLight3D points along -Z, rotate 180° for +Z forward
	spot.light_color = Color(1.0, 0.96, 0.86)
	spot.light_energy = 3.2
	spot.spot_range = 42.0
	spot.spot_angle = 36.0
	spot.spot_attenuation = 1.4
	spot.visible = false
	v.add_child(spot)
	v.headlight_spot = spot

	# Lightweight low-poly CPUParticles3D for engine damage smoke & rear-tire drift smoke
	v.engine_smoke_particles = _create_smoke_particles(
		Vector3(0.0, body_y + bsize.y * 0.45, bsize.z * 0.34),
		MaterialPalette.get_mat("smoke_dark", Color(0.18, 0.18, 0.20), 0.95),
		0.45,
		1.15
	)
	v.add_child(v.engine_smoke_particles)

	v.drift_smoke_particles = _create_smoke_particles(
		Vector3(0.0, 0.22, cfg["wheel_z_rear"]),
		MaterialPalette.get_mat("smoke_tire", Color(0.82, 0.84, 0.86), 0.95),
		0.32,
		0.65
	)
	v.add_child(v.drift_smoke_particles)

	# 4 VehicleWheel3D nodes with tuned mass-scaled suspension
	var wr: float = cfg["wheel_radius"]
	var wx: float = cfg["wheel_x"]
	var wzf: float = cfg["wheel_z_front"]
	var wzr: float = cfg["wheel_z_rear"]
	var rh: float = cfg["ride_height"]
	var stiffness: float = clampf(v.mass * 0.032, 32.0, 140.0)
	var damp_c: float = clampf(sqrt(stiffness * v.mass) * 0.012, 2.2, 7.0)
	var damp_r: float = damp_c * 1.25

	var wheel_specs := [
		{"pos": Vector3(wx, rh, wzf), "front": true},
		{"pos": Vector3(-wx, rh, wzf), "front": true},
		{"pos": Vector3(wx, rh, wzr), "front": false},
		{"pos": Vector3(-wx, rh, wzr), "front": false},
	]

	for ws in wheel_specs:
		var wheel := VehicleWheel3D.new()
		wheel.position = ws["pos"]
		wheel.wheel_radius = wr
		wheel.wheel_rest_length = rh
		wheel.suspension_travel = 0.22
		wheel.suspension_stiffness = stiffness
		wheel.damping_compression = damp_c
		wheel.damping_relaxation = damp_r
		wheel.wheel_friction_slip = v.base_grip
		wheel.wheel_roll_influence = 0.12
		wheel.use_as_steering = ws["front"]
		wheel.use_as_traction = true # AWD traction handles Almaty uphill slopes effortlessly

		# Tire + Alloy Rim visual
		var tire := MeshInstance3D.new()
		var tc := CylinderMesh.new()
		tc.top_radius = wr
		tc.bottom_radius = wr
		tc.height = 0.24
		tc.radial_segments = 12
		tire.mesh = tc
		tire.material_override = tire_mat
		tire.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		wheel.add_child(tire)

		var rim := MeshInstance3D.new()
		var rc := CylinderMesh.new()
		rc.top_radius = wr * 0.58
		rc.bottom_radius = wr * 0.58
		rc.height = 0.26
		rc.radial_segments = 8
		rim.mesh = rc
		rim.material_override = rim_mat
		rim.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		wheel.add_child(rim)

		v.add_child(wheel)
		if ws["front"]:
			v.front_wheels.append(wheel)
		else:
			v.rear_wheels.append(wheel)

	v.position = world_pos + Vector3(0.0, wr + 0.15, 0.0)
	var flat_dir := Vector3(heading_dir.x, 0.0, heading_dir.z)
	if flat_dir.length_squared() > 0.001:
		v.rotation.y = atan2(flat_dir.x, flat_dir.z)
	return v


static func _create_smoke_particles(pos: Vector3, mat: Material, puff_size: float, lifetime: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.emitting = false
	p.amount = 14
	p.lifetime = lifetime
	p.explosiveness = 0.0
	p.direction = Vector3(0.0, 1.0, -0.3)
	p.spread = 35.0
	p.gravity = Vector3(0.0, 2.2, 0.0)
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.6
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var box := BoxMesh.new()
	box.size = Vector3.ONE * puff_size
	box.material = mat
	p.mesh = box
	return p


static func _add_part(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
