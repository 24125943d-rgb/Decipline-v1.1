extends Node3D
## Read-only geometry prediction; never performs visibility/occlusion tests.
var ui: Node
var mesh: ImmediateMesh = ImmediateMesh.new()
var line_material: StandardMaterial3D = StandardMaterial3D.new()
var fill_material: StandardMaterial3D = StandardMaterial3D.new()
var last_lines: PackedVector3Array = PackedVector3Array()
var last_pose: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var instance: MeshInstance3D = MeshInstance3D.new()
	instance.mesh = mesh
	add_child(instance)
	for material: StandardMaterial3D in [line_material, fill_material]:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
	line_material.albedo_color = Color(0.8, 0.83, 0.85, 0.85)
	fill_material.albedo_color = Color(0.55, 0.58, 0.61, 0.16)

static func predicted_transform(actor: Node3D, pose: Dictionary) -> Transform3D:
	var result: Transform3D = actor.global_transform
	result.basis = result.basis.rotated(Vector3.UP, float(pose.yaw) - actor.global_rotation.y)
	result.origin = pose.position
	return result

static func arrow_vertices(origin: Vector3, point: Vector3, kind: String) -> PackedVector3Array:
	origin.y = 0.075
	point.y = origin.y
	var direction: Vector3 = (point - origin).normalized()
	var length: float = 1.5 if kind == "turn" else origin.distance_to(point)
	var tip: Vector3 = origin + direction * length
	var result: PackedVector3Array = PackedVector3Array()
	if length < 0.00001 or direction == Vector3.ZERO:
		return result
	if kind == "turn":
		result.append_array(PackedVector3Array([origin, tip]))
	else:
		var distance: float = 0.0
		while distance < length:
			result.append(origin + direction * distance)
			result.append(origin + direction * minf(distance + 0.18, length))
			distance += 0.3
	for angle: float in [-0.5, 0.5]:
		result.append(tip)
		result.append(tip - direction.rotated(Vector3.UP, angle) * minf(0.35, length * 0.4))
	return result

static func range_vertices(geometry: CharacterRange, owner_pose: Transform3D, height: float) -> PackedVector3Array:
	var result: PackedVector3Array = PackedVector3Array()
	for point: Vector2 in geometry.boundary_points():
		var world: Vector3 = owner_pose * (geometry.offset + Vector3(point.x, 0, point.y))
		world.y = height
		result.append(world)
	return result

static func collision_disk(actor: Node3D, pose: Transform3D) -> Dictionary:
	var collision: CollisionShape3D = actor.get_node_or_null("BodyCollision") as CollisionShape3D
	if collision == null or collision.disabled or not (collision.shape is CapsuleShape3D or collision.shape is SphereShape3D):
		return {}
	var transform: Transform3D = pose * (actor.global_transform.affine_inverse() * collision.global_transform)
	return {"center": transform.origin, "radius": float(collision.shape.radius) * transform.basis.x.length()}

func _ring(center: Vector3, radius: float) -> void:
	center.y = 0.07
	for i: int in 64:
		last_lines.append(center + Vector3(cos(TAU*i/64.0), 0, sin(TAU*i/64.0)) * radius)
		last_lines.append(center + Vector3(cos(TAU*(i+1)/64.0), 0, sin(TAU*(i+1)/64.0)) * radius)

func _process(_delta: float) -> void:
	refresh()

func refresh() -> void:
	mesh.clear_surfaces()
	last_lines.clear()
	last_pose = {}
	if not is_instance_valid(ui) or ui.controller.state != "paused":
		return
	if not is_instance_valid(ui.selector) or not is_instance_valid(ui.selector.selected):
		return
	var actor: Node3D = ui.selector.selected as Node3D
	if not ui.controller._eligible(actor):
		return
	var queued: Dictionary = ui.controller.get_predicted_pose(actor)
	last_pose = queued
	_ring(queued.position, ui.controller.move_radius)
	if ui.has_candidate and not ui.mode.is_empty():
		last_pose = ui.controller.get_preview_pose(actor, ui.mode, ui.candidate_point)
		last_lines.append_array(arrow_vertices(queued.position, ui.candidate_point, ui.mode))
	var owner_pose: Transform3D = predicted_transform(actor, last_pose)
	var disk: Dictionary = collision_disk(actor, owner_pose)
	if not disk.is_empty():
		_ring(disk.center, disk.radius)
	var ranges: Array[PackedVector3Array] = []
	var vision: Node3D = actor.get_node_or_null("Vision") as Node3D
	if vision != null:
		var sector: CharacterRange = CharacterRange.new()
		sector.shape = CharacterRange.Shape.SECTOR
		sector.radius = vision.view_radius
		sector.fov_degrees = vision.fov_degrees
		sector.yaw_offset_degrees = vision.yaw_offset_degrees
		ranges.append(range_vertices(sector, owner_pose * (actor.global_transform.affine_inverse() * vision.global_transform), 0.035))
	var attack: Node = actor.get_node_or_null("Attack")
	if attack != null:
		var shape: CharacterRange = CharacterRange.new()
		if attack.range_geometry != null:
			shape = attack.range_geometry.duplicate(true)
		else:
			shape.shape = attack.range_shape
			shape.radius = attack.attack_range
			shape.fov_degrees = attack.fov_degrees
			shape.box_size = attack.box_size
			shape.offset = attack.offset
			shape.yaw_offset_degrees = attack.yaw_offset_degrees
		ranges.append(range_vertices(shape, owner_pose, 0.045))
	for boundary: PackedVector3Array in ranges:
		for i: int in boundary.size():
			last_lines.append(boundary[i])
			last_lines.append(boundary[(i+1) % boundary.size()])
		if boundary.size() >= 3:
			mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, fill_material)
			for i: int in range(1, boundary.size()-1):
				for vertex: Vector3 in [boundary[0], boundary[i], boundary[i+1]]:
					mesh.surface_add_vertex(vertex)
			mesh.surface_end()
	if not last_lines.is_empty():
		mesh.surface_begin(Mesh.PRIMITIVE_LINES, line_material)
		for vertex: Vector3 in last_lines:
			mesh.surface_add_vertex(vertex)
		mesh.surface_end()
