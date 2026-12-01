class_name Stairs
extends Node3D

var locked: bool = true

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	for child: GeometryInstance3D in get_children():
		if child.material_overlay != null:
			child.material_overlay.albedo_color = Color("a64141")

func unlock():
	for child: GeometryInstance3D in get_children():
		if child.material_overlay != null:
			child.material_overlay = null
	locked = false
