extends Node
## Separate runtime camera; never writes overview transform or its saved orbit state.
var selector: Node
var overview: Camera3D
var camera: Camera3D
var active := false
var overview_state: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	selector = get_parent().get_parent()
	overview = selector.get_node("Camera3D")
	camera = Camera3D.new()
	camera.name = "RuntimeCloseupCamera"
	add_child(camera)

func toggle() -> void:
	if active:
		restore()
		return
	if not is_instance_valid(selector.selected):
		return
	overview_state = {"transform": overview.transform, "fov": overview.fov}
	for property: String in ["_pivot", "_yaw", "_pitch", "_distance"]:
		overview_state[property] = overview.get(property)
	active = true
	overview.set_process(false)
	overview.set_process_unhandled_input(false)
	follow()
	camera.make_current()

func restore() -> void:
	if not active:
		return
	active = false
	if is_instance_valid(overview):
		for property: String in overview_state:
			overview.set(property, overview_state[property])
		overview.make_current()
		overview.set_process(true)
		overview.set_process_unhandled_input(true)

func follow() -> void:
	var target: Node3D = selector.selected if is_instance_valid(selector.selected) else null
	if not is_instance_valid(target) or target.is_queued_for_deletion() or not target.is_inside_tree():
		restore()
		return
	var aim := target.global_position + Vector3.UP * 1.0
	camera.global_position = aim + Basis(Vector3.UP, target.global_rotation.y) * Vector3(0.8, 1.2, 3.5)
	camera.look_at(aim, Vector3.UP)

func _process(_delta: float) -> void:
	if active:
		follow()

func _exit_tree() -> void:
	restore()
