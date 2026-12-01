class_name Entity
extends Node3D

# Make a request to perform a turn-consuming action to the Orchestrator.
@warning_ignore("unused_signal")
signal turn_requested(origin: Node3D, pos: Vector2i, default_action: String)

# Request information from the orchestrator.
@warning_ignore("unused_signal")
signal request_information(origin: Node3D, packet: Dictionary)

# Disables input from this Entity when it's not their turn.
# Only really useful for the player, but...
var can_take_action = false

# Set by Orchestrator every turn with list of valid attack targets
var adjacent_fightables: Array[Entity] = []

@onready
var anim_player = find_child("AnimationPlayer")

var mesh: MeshInstance3D

var attack_audio
var step_audio

var on_interact: Callable = Callable()
var fightable: Fightable = null
var searchable: Searchable = null
var walkable: bool = false

func _init(
	resOn_interact: Callable = Callable(),
	capFightable: Fightable = null,
	capSearchable: Searchable = null,
	capWalkable: bool = false
	) -> void:
		self.on_interact = resOn_interact
		self.fightable = capFightable
		self.searchable = capSearchable
		self.walkable = capWalkable
		
func _ready() -> void:
	mesh = find_child("MeshInstance3D")
	if mesh != null:
		mesh.material_overlay = StandardMaterial3D.new()
		mesh.material_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mesh.material_overlay.albedo_color = Color(0, 0, 0, 0)

func take_turn():
	pass
	
func end_turn():
	pass

# When an entity tries to perform an action, but the Orchestrator does not
# allow it, handle the alternative action.
# e.g. request a move to a tile where an Entity already is => attack instead
# A lot of these are barebones as most Entities can't interact like the player can.
func handle_turn_response(result, pos, _pos_entity: Entity = null):
	match(result.result):
		MoveResult.MoveEnum.INTERACT_AND_MOVE:
			await move(pos)
		MoveResult.MoveEnum.INTERACT:
			pass
		MoveResult.MoveEnum.FAIL:
			pass

func move(target_pos: Vector2i):
	
	
	
	if anim_player != null:
		anim_player.play("move")
		await anim_player.animation_finished
		anim_player.stop()
		
	if step_audio != null:
		step_audio.play()
		
	var move_particle = find_child("MovementParticles")
	if move_particle != null:
		move_particle.emitting = true
	self.position = Vector3(target_pos.x, 0, target_pos.y)

func interact(_pos: Vector2i, _pos_entity: Entity = null):
	pass
	
func attack(_entity: Entity):
		
	if anim_player != null:
		anim_player.play("attack")
		await anim_player.animation_finished
		anim_player.stop()
	
	if attack_audio != null:
		attack_audio.play()
		
func rank_up(factor: float):
	if fightable != null:
		fightable.rank_up(factor)
	
	if mesh != null:
		mesh.scale += Vector3(0.2 * factor, 0.2 * factor, 0.2 * factor)
		if mesh.material_overlay != null:
			mesh.material_overlay.albedo_colour = min(
				mesh.material_overlay.albedo_colour + Color(0, 0, 0, 2.5 * factor * 1),
				Color(0, 0, 0, 1)
			)
