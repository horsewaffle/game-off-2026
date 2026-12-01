class_name Enemy
extends Entity

# Used for enemies to remain dormant until their room is activated
var is_active: bool = false

signal xp_awarded(amount: int)
signal turn_finished

var anim: AnimationPlayer

signal pathfind_to_player_requested(
	entity: Entity,
)

const damage_particle: PackedScene = preload("res://scenes/ui/damage_particle.tscn")

func init(
		pos: Vector2i,
		base_health: int,
		base_power: int,
		base_defence: int,
		base_mult: float,
		base_xp: int,
		floor_number: int,
	):
	var health = FloorDifficulty.get_enemy_health(base_health, floor_number)
	var attack_power = FloorDifficulty.get_enemy_attack(base_power, floor_number)
	var defence = FloorDifficulty.get_enemy_defence(base_defence, floor_number)
	var xp = FloorDifficulty.get_enemy_xp(base_xp, floor_number)
	
	fightable = Fightable.new(health, attack_power, defence, base_mult, xp, -1)
	fightable.dead.connect(_on_death)
	fightable.health_updated.connect(_on_health_updated)

	position = Vector3(pos.x, 0, pos.y)

func _ready() -> void:
	$"Enemy/HealthBar".initialise_health_bar()
	self.on_interact = on_interact_dead
	
	anim = find_child("AnimationPlayer")
	


func _on_death() -> void:
	xp_awarded.emit(fightable.xp)
	self.fightable = null
	self.searchable = Searchable.new(["stick"])
	self.walkable = true
	remove_from_group("turn_listener")


func on_interact_dead():
	return searchable


func take_turn():
	
	if !is_active:
		find_child("InactiveParticles").emitting = true
		
		end_turn()
		
		return
		
	find_child("InactiveParticles").emitting = false
	
	if fightable == null:
		return

	can_take_action = true
	if adjacent_fightables.size() > 0:
		var target = adjacent_fightables.pick_random()
		look_at(target.position)
		target.fightable.receive_damage(self.fightable.attack)
		attack(target)
		end_turn()
	else:
		pathfind_to_player_requested.emit(self)
		
		
func callback_pathfinding(next_pos: Vector2i):
	look_at(Vector3(next_pos.x, 0, next_pos.y))
	turn_requested.emit(self, next_pos, "move")
	end_turn()


func end_turn():
	can_take_action = false
	turn_finished.emit()

func _on_health_updated(_new_health: int, diff: int, is_damage: bool):
	var particle: DamageParticle = damage_particle.instantiate()
	var colour = Color.RED
	if !is_damage:
		colour = Color.GREEN
	else:
		is_active = true
	particle.init_particle(str(diff), colour, self.position + Vector3(0, 1.6, 0), Vector3(randf_range(-1, 1), 1.8, randf_range(-1, 1)), 3)
	add_sibling(particle)
	if anim != null:
		anim.play("hurt")
