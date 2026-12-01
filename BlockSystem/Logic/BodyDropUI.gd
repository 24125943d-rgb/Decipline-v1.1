class_name BodyDropUI
extends VBoxContainer
## An explicit branch destination, including when the branch has no children.
const UIType: GDScript = preload("res://BlockSystem/Logic/BlockUIType.gd")

func statement_owner() -> Control:
	var node: Node = get_parent()
	while node != null:
		if UIType.matches(node, UIType.STATEMENT):
			return node as Control
		node = node.get_parent()
	return null

func _can_drop_data(_position: Vector2, data: Variant) -> bool:
	var statement: Control = statement_owner()
	return statement != null and bool(statement.call("can_drop_in", data, self))

func _drop_data(_position: Vector2, data: Variant) -> void:
	var statement: Control = statement_owner()
	if statement != null:
		statement.call("drop_in", data, self)
