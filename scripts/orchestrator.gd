class_name Orchestrator
extends Node3D

signal floor_changed(floor_number: int)
signal run_finished(floor_number: int)

const stairs_scene = preload("res://scenes/stairs.tscn")
const spawn_safe_distance: int = 4
const neighbour_offsets = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

var floor_number: int = 1
var grid_offset: Vector2i
var stairs_position: Vector2i
var is_changing_floor: bool = false
var enemy_turn_running: bool = false
var run_ended: bool = false

func _ready():
	add_child(map_generator)
	instantiate_floor()
	
func get_reachable_tiles(start: Vector2i) -> Dictionary[Vector2i, int]:
	var distances: Dictionary[Vector2i, int] = {start: 0}
	var pending: Array[Vector2i] = [start]
	var index: int = 0

	while index < pending.size():
		var position_2d = pending[index]
		index += 1

		for offset: Vector2i in neighbour_offsets:
			var next_position = position_2d + offset

			if not distances.has(next_position) and is_in_bounds(next_position):
				distances[next_position] = distances[position_2d] + 1
				pending.append(next_position)

	return distances


func instantiate_stairs(reachable_tiles: Dictionary[Vector2i, int]):
	var furthest_distance: int = -1

	for position_2d: Vector2i in reachable_tiles:
		if reachable_tiles[position_2d] > furthest_distance:
			stairs_position = position_2d
			furthest_distance = reachable_tiles[position_2d]

	var tile_position = stairs_position + grid_offset
	tile_grid[tile_position.y][tile_position.x] = ">"
	var stairs_instance = stairs_scene.instantiate()

	current_floor.add_child(stairs_instance)
	stairs_instance.position = Vector3(stairs_position.x, 0, stairs_position.y)


func instantiate_enemies(reachable_tiles: Dictionary[Vector2i, int]):
	var spawn_positions: Array[Vector2i] = []
	var player_position = live_entities[player]

	for position_2d: Vector2i in reachable_tiles:
		var distance = (position_2d - player_position).abs()

		if distance.x + distance.y < spawn_safe_distance:
			continue

		if position_2d == stairs_position or position_2d in live_entities.values():
			continue

		spawn_positions.append(position_2d)

	spawn_positions.shuffle()

	var enemy_count = mini(FloorDifficulty.get_enemy_count(floor_number), spawn_positions.size())

	for index in range(enemy_count):
		instantiate_enemy(spawn_positions[index])


func instantiate_enemy(pos: Vector2i):
	var new_enemy: Enemy = enemy_scene.instantiate()

	new_enemy.floor_number = floor_number
	new_enemy.position = Vector3(pos.x, 0, pos.y)
	new_enemy.turn_requested.connect(_on_turn_requested)
	new_enemy.xp_awarded.connect(player.gain_xp)
	new_enemy.pathfind_to_player_requested.connect(_on_pathfind_to_player_requested)

	live_entities[new_enemy] = pos
	current_floor.add_child(new_enemy)


# The Orchestrator should be responsible for the game state. This includes:
# - Instantiating the Floor that the player is on
# - Spawning Entities onto that floor - including Enemies
# - Passing game events around to their recipients - prompts to take their turn, attacks, etc.
# The logic for these events can be delegated to child scripts, but the calls to actually perform them
# should pass through the Orchestrator at least once.

# Also, connect children to the Orchestrator using signals/groups/etc not direct code!
# We don't know where each one will be in the Scene, so hardcoding paths is a recipe for disaster,
# especially for one-to-many relationships with Nodes that may not persist, like Orchestrator:Enemy

# ||=========================|| #
# ||         SIGNALS         || #
# ||=========================|| #

# Emitted when a Floor is ready for gameplay, for the turn loop to start
signal floor_readied

# Emitted when a Floor is finished, to pause turn loop and begin cleanup/start new Floor instantiation
signal floor_finished

# Emitted in response to a request from an Entity
signal turn_response(fulfilled: bool, packet: Dictionary)

# ||=========================|| #
# ||  GAME SPACE VARIABLES   || #
# ||=========================|| #

# Used for fade-in at scene instantiation
var fade: bool = true
var fade_percent: float = 1

# Reference to the player controller. Should be empty until the Orchestrator instantiates the player
const player_scene = preload("res://scenes/entities/player_character.tscn")
var player
var player_camera: Camera3D = null

const enemy_scene = preload("res://scenes/entities/enemy.tscn")

const ui_scene = preload("res://scenes/ui/world_ui.tscn")
var ui_instance

const floor_scene = preload("res://scenes/floor.tscn")

# Reference to the current floor the game is on.
var current_floor: Node3D

# Number set at floor instantiation as difficulty multiplier
var floor_multiplier: float = 1

# List of all rooms for use in activating enemies
var rooms: Array

# Grid of floor/wall tiles used to determine if a tile is traversible.
var tile_grid: Array

# A* implementation for enemy pathfinding
var a_star: AStarGrid2D

# Reference to all currently instantiated Entities and positions - this includes the PlayerController!
var live_entities: Dictionary[Entity, Vector2i]

# Reference to the map generating algorithm
var map_generator = MapGenerator.new()


# ||=========================|| #
# || INSTANTIATION FUNCTIONS || #
# ||=========================|| #

# Wrapper function for instantiating a Floor when the player moves to it. This should:
# - Generate the Floor geometry
# - Spawn Entities into the Floor
# - Move the generated Floor into the Game scene
# - Spawn the PlayerController onto the Floor
# - Emit a floor_readied signal when done, to signal beginning of gameplay
func instantiate_floor():

	is_changing_floor = true
	
	# Disable player action while floor loading
	if player != null:
		player.can_take_action = false
  
	# Generate the floor, and build it into the GridMap
	var dungeon = map_generator.generate_map(40, "■", " ", 1, 20)
	tile_grid = dungeon["grid"]
	rooms = dungeon["rooms"]
	var temp_rooms: Array = dungeon["rooms"].duplicate()
	
	current_floor = floor_scene.instantiate()
	
	var grid_map: GridMap = current_floor.get_node("GridMap")
	grid_map.build(tile_grid)
	add_child(current_floor)
	
	# Set offset for converting from grid array to world co-ords
	grid_offset = Vector2i(tile_grid[0].size() / 2, tile_grid.size() / 2)

	# Offset the GridMap mesh such that the nodes in the grid are
	# in the middle of their corresponding tiles.
	grid_map.position -= Vector3(0.5, 0, 0.5)
	
	# Instantiate the a_star node graph
	read_grid_into_pathfinding()
	
	# Pick a random room as the spawn room...
	var spawn_room = rooms.pick_random()
	temp_rooms.erase(spawn_room)
	instantiate_spawn_room(spawn_room)
	
	# Pick another room as the exit room...
	var exit_room = rooms.pick_random()
	temp_rooms.erase(exit_room)
	# instantiate_exit_room(exit_room)

  # TODO: roll this into instantiate_exit_room
	var reachable_tiles = get_reachable_tiles(live_entities[player])
	instantiate_stairs(reachable_tiles)
	
  # ... then instantiate the rest of the room with enemies/loot
	for room in temp_rooms:
		instantiate_room(room)
	
	# Give the player their starting deck
	# TODO: Only do this on the first floor, load from inventory otherwise
	instantiate_starter_deck()
	
	# Add the UI into the scene
	if ui_instance == null:
		spawn_ui()
	
	# Floor generation complete. Pass control to the player and start the
	# turn cycle.
	is_changing_floor = false
  
	floor_changed.emit(floor_number)
	floor_readied.emit()
	ui_instance.trigger_fade_in()
	await ui_instance.fade_complete
	
  
	player.adjacent_fightables = get_adjacent_fightables(player)
	player.take_turn()
 


# TODO: Maybe roll all the room functions into one function with an extra param?
func instantiate_room(room: Dictionary):
	var x1 = room["x"] - 20
	var y1 = room["y"] - 20
	var x2 = x1 + room["width"] - 1
	var y2 = y1 + room["length"] - 1
	
	var enemy_no = randi_range(ceil(floor_multiplier / 2.0), round(floor_multiplier))
	for idx in range(enemy_no):
		instantiate_enemy(
			Vector2i(
				randi_range(x1, x2),
				randi_range(y1, y2)
			)
		)
func instantiate_spawn_room(room: Dictionary):
	var x1 = room["x"] - 20
	var y1 = room["y"] - 20
	var x2 = x1 + room["width"] - 1
	var y2 = y1 + room["length"] - 1
	
	if player == null:
		instantiate_player_controller(
			Vector2i(
					randi_range(x1, x2),
					randi_range(y1, y2)
			)
		)
	else:
		var spawn_position = Vector2i(randi_range(x1, x2), randi_range(y1, y2))
		player.position = Vector3(spawn_position.x, 0, spawn_position.y)
		live_entities[player] = spawn_position

		player.adjacent_fightables.clear()
		player_camera.snap_to_player()
	
# Wrapper function for spawning an Entity into the current Floor.
func instantiate_entity():
	pass



# Wrapper function for instantiating the PlayerController
func instantiate_player_controller(pos: Vector2i):
	player = player_scene.instantiate()
	player.init_stats()
	add_child(player)

	player.fightable.dead.connect(_on_player_death)

	player.turn_requested.connect(_on_turn_requested)
	player.enemy_turn_triggered.connect(_on_enemy_turn_triggered)

	player.position = Vector3(pos.x, 0, pos.y)
	live_entities[player] = pos
	
		# Add camera separately, allowing for rotation-independent smooth movement
	player_camera = Camera3D.new()
	player_camera.set_script(load("res://scripts/player/player_camera.gd"))


	add_child(player_camera)
	player_camera.init_player_camera(player)
	
func instantiate_starter_deck():
	var card = Card.new("bsl1", "Bitshift Left 1", CardFunctions.get_card_info("bsl1")[3], CardFunctions.bsl1)
	player.deck.add_to_roster(card)
	
	card = Card.new("bsl2", "Bitshift Left 2", CardFunctions.get_card_info("bsl2")[3], CardFunctions.bsl2)
	player.deck.add_to_roster(card)
	
	card = Card.new("bm81", "Bitmask 8 =1", CardFunctions.get_card_info("bm81")[3], CardFunctions.bm81)
	player.deck.add_to_roster(card)
	
	card = Card.new("orm", "OR Mask 15", CardFunctions.get_card_info("orm")[3], CardFunctions.or_mask.bind(15))
	player.deck.add_to_roster(card)
	
	card = Card.new("xorm", "XOR Mask 15", CardFunctions.get_card_info("xorm")[3], CardFunctions.xor_mask.bind(15))
	player.deck.add_to_roster(card)
	
	player.deck.reset_deck()
	
# Helper function for listening to UI signals
func spawn_ui():
	ui_instance = ui_scene.instantiate()
	add_child(ui_instance)
	ui_instance.init_stats(player)
	ui_instance.ui_attack_prepared.connect(_on_ui_attack_prepared)
	floor_changed.connect(ui_instance.update_floor)
	floor_finished.connect(ui_instance.on_floor_finished)
	run_finished.connect(ui_instance.on_run_finished)


func advance_floor():
	if is_changing_floor or run_ended or enemy_turn_running:
		return
	
	is_changing_floor = true
	
	ui_instance.trigger_fade_out()
	await ui_instance.fade_complete
	

	player.can_take_action = false
	floor_finished.emit()
	live_entities.clear()
	
	# Should be done when nodes are freed but better safe than sorry
	for nodes in get_tree().get_nodes_in_group("turn_listener"):
		nodes.remove_from_group("turn_listener")

	remove_child(current_floor)
	current_floor.queue_free()

	floor_number += 1
	instantiate_floor()
	
func _on_enemy_turn_triggered():
	if is_changing_floor or run_ended or enemy_turn_running:
		return

	enemy_turn_running = true
	for entity: Entity in get_tree().get_nodes_in_group("turn_listener"):
		if run_ended:
			break

		if not live_entities.has(entity) or entity.fightable == null:
			continue

		entity.adjacent_fightables = get_adjacent_fightables(entity)
		
		# Slow nearby entities down for player to understand better
		if entity.position.distance_to(player.position) <= 4.0:
			await get_tree().create_timer(0.3).timeout
		
		await entity.take_turn()

	enemy_turn_running = false

	# After entities are done taking their turn, pass turn back to player.
	if not run_ended:
		player.adjacent_fightables = get_adjacent_fightables(player)
		player.take_turn()

func _on_ui_attack_prepared(target_pos: Vector2i):
	if is_changing_floor or run_ended or not player.can_take_action:
		return

	var distance = (target_pos - live_entities[player]).abs()
	if distance.x + distance.y != 1:
		return

	if target_pos in live_entities.values():
		var target_ent: Entity = live_entities.find_key(target_pos)
		if target_ent.fightable != null:
			player.can_take_action = false
			player.attack(target_ent)
			player.end_turn()


func _on_turn_requested(entity: Entity, pos: Vector2i, action: String):
	if is_changing_floor or run_ended or not live_entities.has(entity):
		return
	if action != "move" or not entity.can_take_action:
		return
	if entity == player:
		player.can_take_action = false
	elif not enemy_turn_running:
		return

	var result = process_move(entity, pos)
	if result.result == MoveResult.MoveEnum.SUCCESS:
		await entity.move(pos)
	else:
		await entity.handle_turn_response(result, pos, result.occupant)

	entity.end_turn()

func _on_pathfind_to_player_requested(entity: Entity):
	var next_pos = a_star.get_point_path(live_entities[entity], live_entities[player]).get(1)
	entity.callback_pathfinding(next_pos)
			

func process_move(entity: Entity, target: Vector2i) -> MoveResult:
	
	if not live_entities.has(entity):
		return MoveResult.new(MoveResult.MoveEnum.FAIL)

	var current_position = live_entities[entity]
	if not is_in_bounds(target):
		return MoveResult.new(MoveResult.MoveEnum.FAIL, current_position)

	if target == stairs_position:
		if entity != player:
			return MoveResult.new(MoveResult.MoveEnum.FAIL, current_position)
		else:
			advance_floor()
			return MoveResult.new(MoveResult.MoveEnum.SUCCESS, target)
	
	if target in live_entities.values():
		var occupant: Entity = live_entities.find_key(target)
		if occupant.walkable:
			live_entities.erase(occupant)
			live_entities[entity] = target
			occupant.queue_free()
			return MoveResult.new(MoveResult.MoveEnum.INTERACT_AND_MOVE, target, occupant)
		return MoveResult.new(MoveResult.MoveEnum.INTERACT, current_position, occupant)
		
	live_entities[entity] = target
	if entity is PlayerController:
		var room = room_check(target)
		if room != null:
			for turn_ent: Entity in get_tree().get_nodes_in_group("turn_listener"):
				var pos = live_entities[turn_ent]
				var x1 = room["x"] - 20
				var y1 = room["y"] - 20
				
				var x2 = x1 + room["width"] - 1
				var y2 = y1 + room["length"] - 1
				
				if (pos.x >= x1 and pos.x <= x2
					and pos.y >= y1 and pos.y <= y2):
						turn_ent.is_active = true
	return MoveResult.new(MoveResult.MoveEnum.SUCCESS, target)


func is_in_bounds(grid_position: Vector2i) -> bool:
	# Grid array counts from 0->40, whereas co-ords count from -20->20

	var offset_position = grid_position + grid_offset
	if (
		tile_grid.size() <= offset_position.y 
		or tile_grid[offset_position.y].size() <= offset_position.x
	):
		return false
	return (
		tile_grid[offset_position.y][offset_position.x] != "■"
	)


func get_adjacent_fightables(entity: Entity) -> Array[Entity]:
	var adj_fightables_list: Array[Entity] = []
	if not live_entities.has(entity):
		return adj_fightables_list

	var entity_pos = live_entities[entity]
	for offset: Vector2i in neighbour_offsets:
		var query_pos = entity_pos + offset
		if query_pos in live_entities.values():
			var query_entity: Entity = live_entities.find_key(query_pos)
			if query_entity.fightable == null or query_entity.fightable.death_check():
				continue
			if entity is PlayerController or query_entity is PlayerController:
				adj_fightables_list.append(query_entity)
	return adj_fightables_list
	
# Check if the position is in a room, and return the room if so, otherwise null
func room_check(pos: Vector2i):
	for room in rooms:
		var x1 = room["x"] - 20
		var y1 = room["y"] - 20
		var x2 = x1 + room["width"]
		var y2 = y1 + room["length"]
		if pos.x in range(x1, x2) and pos.y in range(y1, y2):
			return room
	return null

func read_grid_into_pathfinding():
	a_star = AStarGrid2D.new()
	a_star.region = Rect2i(-20, -20, 40, 40)
	a_star.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_NEVER
	a_star.update()
	for idx_y in range(tile_grid.size()):
		for idx_x in range(tile_grid[0].size()):
			if tile_grid[idx_y][idx_x] != " ":
				a_star.set_point_solid(Vector2i(idx_x - 20, idx_y - 20))


func _on_player_death():
	if run_ended:
		return
	run_ended = true
	player.can_take_action = false
	run_finished.emit(floor_number)
