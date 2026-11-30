class_name Enemy
extends Entity

# Used for enemies to remain dormant until their room is activated
var is_active: bool = false

signal xp_awarded(amount: int)

signal pathfind_to_player_requested(
	entity: Entity,
)

func _ready() -> void:
	fightable = Fightable.new(20, 20, 5, 1, 20)
	# (health, attack, defence, mult, xp)
	
	fightable.dead.connect(_on_death)
	$"Enemy/HealthBar".initialise_health_bar()
	
	self.on_interact = on_interact_dead
	
func _on_death() -> void:
	print(self, " died!")
	xp_awarded.emit(fightable.xp)
	self.fightable = null
	self.searchable = Searchable.new(["stick"])
	self.walkable = true
	remove_from_group("turn_listener")
	
func on_interact_dead():
	return searchable

func take_turn():
	
	if !is_active:
		var offset = [Vector2i(1,0), Vector2i(0,1), Vector2i(-1,0), Vector2i(0,-1)].pick_random()
		@warning_ignore("narrowing_conversion")
		var target_pos = Vector2i(position.x, position.z) + offset
		look_at(Vector3(target_pos.x, 0, target_pos.y))
		
		return
	
	if adjacent_fightables.size() > 0:
		var target = adjacent_fightables.pick_random()
		look_at(target.position)
		target.fightable.receive_damage(self.fightable.attack)
	else:
		pathfind_to_player_requested.emit(self)
		
		
func callback_pathfinding(next_pos: Vector2i):
	print("trying to move to ", next_pos)
	look_at(Vector3(next_pos.x, 0, next_pos.y))
	turn_requested.emit(self, next_pos, "move")
