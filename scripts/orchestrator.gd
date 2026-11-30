class_name Orchestrator
extends Node3D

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

# Reference to the player controller. Should be empty until the Orchestrator instantiates the player
const player_scene = preload("res://scenes/entities/player_character.tscn")
var player
var player_camera: Camera3D = null

const enemy_scene = preload("res://scenes/entities/enemy.tscn")

const ui_scene = preload("res://scenes/ui/world_ui.tscn")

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
	var dungeon = map_generator.generate_map(40, "■", " ", 1, 20)
	var floor_instance = floor_scene.instantiate()
	tile_grid = dungeon["grid"]
	rooms = dungeon["rooms"]
	var temp_rooms: Array = dungeon["rooms"].duplicate()
	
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
	
	for room in temp_rooms:
		instantiate_room(room)
	
	# ... then instantiate the rest of the room with enemies/loot
	
	add_child(floor_instance)
	floor_instance.get_node("GridMap").build(tile_grid)
	
	var grid_map: GridMap = floor_instance.get_node("GridMap")
	
	# Offset the actual map such that the nodes in the grid are in the middle of
	# their corresponding tiles.
	grid_map.position -= Vector3(0.5, 0, 0.5)
	
	floor_readied.emit()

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
	
	instantiate_player_controller(
		Vector2i(
				randi_range(x1, x2),
				randi_range(y1, y2)
		)
	)
	
# Wrapper function for spawning an Entity into the current Floor.
func instantiate_entity():
	pass
	
func instantiate_enemy(pos: Vector2i):
	var new_enemy: Entity = enemy_scene.instantiate()
	add_child(new_enemy)
	live_entities[new_enemy] = pos
	new_enemy.position = Vector3(pos.x, 0, pos.y)
	new_enemy.turn_requested.connect(_on_turn_requested)
	new_enemy.pathfind_to_player_requested.connect(_on_pathfind_to_player_requested)

# Wrapper function for instantiating the PlayerController
func instantiate_player_controller(pos: Vector2i):
	player = player_scene.instantiate()
	player.init_stats()
	add_child(player)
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
	var card = Card.new("bsr1", "Bitshift Right 1", "test", CardFunctions.bsr1)
	player.deck.add_to_roster(card)
	card = Card.new("bsr2", "Bitshift Right 2", "test", CardFunctions.bsr2)
	player.deck.add_to_roster(card)
	card = Card.new("bm81", "Bitmask 8 =1", "test", CardFunctions.bm81)
	player.deck.add_to_roster(card)
	
	player.deck.reset_deck()

	# Add camera separately, allowing for rotation-independent smooth movement
	player_camera = Camera3D.new()
	player_camera.set_script(load("res://scripts/player/player_camera.gd"))
	add_child(player_camera)
	player_camera.init_player_camera(player)
	
# Helper function for listening to UI signals
func spawn_ui():
	var ui_instance = ui_scene.instantiate()
	add_child(ui_instance)
	ui_instance.init_stats(player)
	ui_instance.ui_attack_prepared.connect(_on_ui_attack_prepared)


# Currently, the Orchestrator spawns in a Floor when added to the scene for testing. Eventually,
# this should stop being the case - the Orchestrator will be triggered by the game starting
# from the menu.
func _ready():
	
	print_debug("[Orchestrator] Beginning floor instantiation...")
	instantiate_floor()
	print_debug("[Orchestrator] Floor instantiation finished.")
	
	print_debug("[Orchestrator] Giving the player some cards...")
	instantiate_starter_deck()
	print_debug("[Orchestrator] Gave the player some cards.")
	
	print_debug("[Orchestrator] Spawning UI...")
	spawn_ui()
	print_debug("[Orchestrator] UI spawned.")
	
	print_debug("[Orchestrator] Spawning one test Enemy...")
	instantiate_enemy(Vector2i(1, 1))
	print_debug("[Orchestrator] One enemy spawned.")
	floor_readied.emit()
	
	player.take_turn()
	
func _on_enemy_turn_triggered():
	
	# Let all non-player entities take their turn...
	for entity: Entity in get_tree().get_nodes_in_group("turn_listener"):
		entity.adjacent_fightables = get_adjacent_fightables(entity)
		
		# Slow nearby entities down for player to understand better
		if entity.position.distance_to(player.position) <= 4.0:
			await get_tree().create_timer(0.3).timeout
		
		await entity.take_turn()
		
		
	
	# After entities are done taking their turn, pass turn back to player.
	player.adjacent_fightables = get_adjacent_fightables(player)
	player.take_turn()

func _on_ui_attack_prepared(target_pos: Vector2i):
	if target_pos in live_entities.values():
			var target_ent = live_entities.find_key(target_pos)
			if (target_ent.fightable != null):
				player.attack(target_ent)
				player.end_turn()


func _on_turn_requested(entity: Entity, pos: Vector2i, action: String):
	var result: MoveResult
	match(action):
		"move":
			result = process_move(entity, pos)
			if result.result == MoveResult.MoveEnum.SUCCESS:
				await entity.move(pos)
				entity.end_turn()
			else:
				await entity.handle_turn_response(result, pos, result.occupant)
				entity.end_turn()

func _on_pathfind_to_player_requested(entity: Entity):
	var next_pos = a_star.get_point_path(live_entities[entity], live_entities[player]).get(1)
	entity.callback_pathfinding(next_pos)
			
func process_move(entity: Entity, target: Vector2i) -> MoveResult:
	
	var current_position = live_entities[entity]
	if not is_in_bounds(target):
		return MoveResult.new(MoveResult.MoveEnum.FAIL, current_position)
	
	if target in live_entities.values():
		var occupant = live_entities.find_key(target)
		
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
	var offset_position = grid_position + Vector2i(20, 20)
	if (
		tile_grid.size() <= offset_position.y 
		or tile_grid[offset_position.y].size() <= offset_position.x
	):
		return false
	return (
		tile_grid[offset_position.y][offset_position.x] == " "
	)

func get_adjacent_fightables(entity: Entity) -> Array[Entity]:
	var adj_fightables_list: Array[Entity] = []
	var entity_pos = live_entities[entity]
	for offset in [Vector2i(1,0), Vector2i(0,1), Vector2i(-1,0), Vector2i(0,-1)]:
		var query_pos = entity_pos + offset
		if query_pos in live_entities.values():
			var query_entity = live_entities.find_key(query_pos)
			if (entity is PlayerController and query_entity.fightable != null):
				adj_fightables_list.append(query_entity) 
			elif query_entity is PlayerController:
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
