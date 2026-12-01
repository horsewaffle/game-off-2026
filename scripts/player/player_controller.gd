class_name PlayerController
extends Entity

const damage_particle = preload("res://scenes/ui/damage_particle.tscn")

signal enemy_turn_triggered
signal camera_pos_updated(target_pos: Vector2i)
signal attack_completed

# Reference back to the Orchestrator for receiving signals
var orchestrator: Orchestrator

# Array of cards selected for use in attack
var selected_cards: Array[Card]

# Deck the player has currently.
var deck: Deck

var max_hand_size: int = 1

var xp: int

@onready
var rotation_container: Node3D = $PlayerRotationContainer

var player_level: int = 1

# Called by Orchestrator after instantiation, initialises player stats
# and passes reference to Orchestrator
func init_stats():
	# (max health, attack, defence, mult, xp)
	self.fightable = Fightable.new(20, 5, 10, 2.0, 0, 20)
	self.fightable.health_updated.connect(_on_health_updated)
	self.fightable.xp_updated.connect(_on_xp_updated)
	deck = Deck.new([])
	
	# Attach Entity variables to audio players
	attack_audio = find_child("AttackPlayer")
	step_audio = find_child("StepPlayer")


func _input(_event) -> void:
	# Logic for actions that are considered a turn - prevent user from getting
	# more than one action per enemy turn by disabling input until all enemies
	# are happy with their turn.
	#
	# ... this is just movement for now.
	if (can_take_action):
		# I wonder what would happen if you pressed two actions at the EXACT
		# same time?
		if Input.is_action_just_pressed("MOVE_UP"):
			rotation_container.set_rotation(Vector3(0, 0, 0))
			request_tile(Vector2i(0, -1))
		elif Input.is_action_just_pressed("MOVE_DOWN"):
			rotation_container.set_rotation(Vector3(0, PI, 0))
			request_tile(Vector2i(0, 1))
		elif Input.is_action_just_pressed("MOVE_LEFT"):
			rotation_container.set_rotation(Vector3(0, PI / 2, 0))
			request_tile(Vector2i(-1, 0))
		elif Input.is_action_just_pressed("MOVE_RIGHT"):
			rotation_container.set_rotation(Vector3(0, 3 * PI / 2, 0))
			request_tile(Vector2i(1, 0))

func request_tile(offset_pos: Vector2i):
	
	@warning_ignore("narrowing_conversion")
	var target_pos = Vector2i(position.x, position.z) + offset_pos
	turn_requested.emit(self, target_pos, "move")

func handle_turn_response(result, pos, pos_entity: Entity = null):
	match(result.result):
		MoveResult.MoveEnum.INTERACT_AND_MOVE:
			interact(pos, pos_entity)
			await move(pos)
		MoveResult.MoveEnum.INTERACT:
			await interact(pos, pos_entity)
		MoveResult.MoveEnum.FAIL:
			pass
			
func move(target_pos: Vector2i):
	camera_pos_updated.emit(target_pos)
	can_take_action = false

	await super(target_pos)

func interact(pos: Vector2i, pos_entity: Entity = null):
	if pos_entity == null:
		return
		
	if pos_entity.fightable != null:
		attack(pos_entity)
	else:
		var interact_return = pos_entity.on_interact.call()

func attack(entity: Entity):
	can_take_action = false
	if entity.fightable != null:
		var final_attack = AttackCalculator.calculate(self.fightable.attack, selected_cards)
		entity.fightable.receive_damage(final_attack)
		attack_completed.emit()
	await super(entity)

func take_turn():
	can_take_action = not fightable.death_check()
	
func end_turn():
	await get_tree().create_timer(0.3).timeout
	if not fightable.death_check():
		enemy_turn_triggered.emit()

func gain_xp(amount: int) -> void:
	fightable.xp += amount
	fightable.xp_updated.emit(fightable.xp)
	
func _on_health_updated(_new_health: int, diff: int, is_damage: bool):
	var particle: DamageParticle = damage_particle.instantiate()
	var colour = Color.RED
	if !is_damage:
		colour = Color.GREEN
	particle.init_particle(str(diff), colour, self.position, Vector3(randf_range(-1, 1), 1.8, randf_range(-1, 1)), 3)
	add_sibling(particle)
	var anim = find_child("AnimationPlayer")
	if anim != null:
		anim.play("hurt")

func _on_xp_updated(_new_xp: int):
	if fightable.xp >= fightable.max_xp:
		await get_tree().create_timer(1).timeout
		player_level += 1
		max_hand_size += 1
		fightable.max_xp = ceil(1.5 * fightable.max_xp)
		fightable.rank_up(0.5)
		
		fightable.xp = 0
		fightable.health_updated.emit(fightable.health, 0, false)
		fightable.xp_updated.emit(0)
		
		find_child("LevelParticle").emitting = true
