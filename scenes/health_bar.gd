extends ProgressBar

var camera: Camera3D

@onready
var parent_enemy: Enemy = get_parent().get_parent()

@onready
var health_value_label: Label = find_child("HealthValueLabel")

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	camera = get_viewport().get_camera_3d()
	visible = false
		

func initialise_health_bar() -> void:
	camera = get_viewport().get_camera_3d()
	max_value = parent_enemy.fightable.health
	value = parent_enemy.fightable.health
	parent_enemy.fightable.health_updated.connect(_on_health_updated_ui)
	visible = parent_enemy.fightable.health != parent_enemy.fightable.max_health

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	var screen_pos = camera.unproject_position(get_parent().global_position + Vector3(0, 0.75, 0)) 
	global_position = screen_pos
	global_position += Vector2(-get_rect().size.x / 2, 0)

func _on_health_updated_ui(new_health: int, _diff: int, _is_damage: bool):
	value = new_health
	
	if health_value_label != null:
		health_value_label.text = str(parent_enemy.fightable.health) + "/" + str(parent_enemy.fightable.max_health)
	visible = parent_enemy.fightable.health != parent_enemy.fightable.max_health
