extends Control
## Scene-local portrait UI. Only appearance geometry is instanced.
var ui: Node
var cards: Dictionary = {}
var menus: Dictionary = {}
var tweens: Dictionary = {}
var selected_letter: String = ""

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for letter: String in ["A", "B", "C"]:
		var index: int = cards.size()
		var card: Button = Button.new()
		card.name = "Portrait" + letter
		card.anchor_top = 0.0
		card.anchor_bottom = 0.0
		card.position = Vector2(20 + index * 140, size.y - 156)
		card.size = Vector2(128, 132)
		card.focus_mode = Control.FOCUS_NONE
		add_child(card)
		cards[letter] = card
		card.pressed.connect(ui._action.bind(letter))
		var viewport: SubViewport = SubViewport.new()
		viewport.name = "PortraitViewport"
		viewport.size = Vector2i(192, 144)
		viewport.own_world_3d = true
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		card.add_child(viewport)
		var appearance: Node3D = preload("res://scenes/mouse_appearance.tscn").instantiate()
		appearance.process_mode = Node.PROCESS_MODE_DISABLED
		viewport.add_child(appearance)
		var bounds: AABB = AABB()
		var first: bool = true
		for mesh: MeshInstance3D in appearance.find_children("*", "MeshInstance3D", true, false):
			var box: AABB = mesh.global_transform * mesh.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
		var center: Vector3 = bounds.get_center()
		var extent: float = maxf(bounds.size.length(), 0.5)
		var camera: Camera3D = Camera3D.new()
		viewport.add_child(camera)
		camera.position = center + Vector3(0.9, 0.55, 1.4).normalized() * extent * 1.4
		camera.look_at(center)
		camera.make_current()
		var light: DirectionalLight3D = DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-35, -30, 0)
		viewport.add_child(light)
		var image: TextureRect = TextureRect.new()
		image.position = Vector2(4, 4)
		image.size = Vector2(120, 90)
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.texture = viewport.get_texture()
		image.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(image)
		var label: Label = Label.new()
		label.text = letter
		label.position = Vector2(54, 96)
		label.add_theme_font_size_override("font_size", 24)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(label)
		var menu: VBoxContainer = VBoxContainer.new()
		menu.position = Vector2(0, -112)
		menu.size = Vector2(128, 108)
		card.add_child(menu)
		menus[letter] = menu
		for title: String in ["Move", "Turn", "Close-up / Overview"]:
			var button: Button = Button.new()
			button.text = title
			button.focus_mode = Control.FOCUS_NONE
			menu.add_child(button)
			button.pressed.connect(ui._action.bind(title))
	ui.selector.selection_changed.connect(sync_selection)
	sync_selection(ui.selector.selected)

func sync_selection(actor: Character) -> void:
	ui.clear_candidate()
	selected_letter = ""
	for letter: String in cards:
		var friend: Node = ui.selector.get_node_or_null("Character" + letter)
		var chosen: bool = is_instance_valid(actor) and actor == friend
		if chosen:
			selected_letter = letter
		var card: Button = cards[letter]
		if tweens.has(letter):
			(tweens[letter] as Tween).kill()
		var tween: Tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tweens[letter] = tween
		tween.tween_property(card, "position:y", size.y - (172.0 if chosen else 156.0), 0.16)
		menus[letter].visible = chosen
	refresh_gate()

func refresh_gate() -> void:
	for letter: String in cards:
		var actor: Node = ui.selector.get_node_or_null("Character" + letter)
		cards[letter].disabled = not is_instance_valid(actor)
		var menu: VBoxContainer = menus[letter]
		for index: int in 2:
			(menu.get_child(index) as Button).disabled = ui.controller.state != "paused" or not ui.controller._eligible(actor)
		if not is_instance_valid(actor):
			menu.hide()
