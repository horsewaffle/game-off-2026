extends Control

var player: PlayerController

@onready
var health_bar: ProgressBar = find_child("HealthBar")

@onready
var xp_bar: ProgressBar = find_child("XPBar")

@onready
var hand: HandController = find_child("DrawnCardsContainer")

@onready
var stats: Control = find_child("StatsBox")

@onready
var attack_button = find_child("AttackButton")

@onready
var deck_button = find_child("DeckButton")

@onready
var floor_label: Label = find_child("FloorLabel")

@onready
var attack_container: HBoxContainer = find_child("AttackValueContainer")

var fade_in: bool = false
var fade_out: bool = false
var fade_value: float = 0
signal fade_complete

# TODO: Better way to propagate this than just passing it up?
signal ui_attack_prepared(target_pos: Vector2i)

func init_stats(player_ref: PlayerController):
	player = player_ref
	player.enemy_turn_triggered.connect(_on_enemy_turn_triggered)
	
	# Update health and XP stats for the first time
	_on_health_updated(player.fightable.max_health, 0, false)
	_on_xp_updated(player.fightable.xp)
	
	update_attack_value(player.fightable.attack)
	
	xp_bar.value = player.fightable.xp
	
	player.fightable.health_updated.connect(_on_health_updated)
	player.fightable.xp_updated.connect(_on_xp_updated)
	
	hand.selected_cards_updated.connect(_on_selected_cards_updated)

	player.attack_completed.connect(hand.consume_selected_cards.bind(player.deck))
	
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	attack_button.ui_attack_prepared.connect(_on_ui_attack_prepared)
	attack_button.attack_button_pressed.connect(_on_attack_button_pressed)
	
	deck_button.card_drawn.connect(_on_card_drawn)


	
func _process(delta):
	if player != null:
		attack_button.disabled = !player.can_take_action
	
	if fade_in and fade_value <= 1:
		fade_value += delta / 5
		$FadeRect.set_modulate(lerp($FadeRect.get_modulate(), Color(0.0, 0.0, 0.0, 0.0), fade_value))
		if $FadeRect.get_modulate().is_equal_approx(Color(0, 0, 0, 0)):
			fade_complete.emit()
			fade_in = false
			
	if fade_out and fade_value <= 1:
		fade_value += delta / 5
		$FadeRect.set_modulate(lerp($FadeRect.get_modulate(), Color(0.0, 0.0, 0.0, 1.0), fade_value))
		if $FadeRect.get_modulate().is_equal_approx(Color(0, 0, 0, 1.0)):
			fade_complete.emit()
			fade_out = false
	
func _on_ui_attack_prepared(target_pos: Vector2i):
	ui_attack_prepared.emit(target_pos)
	
func _on_attack_button_pressed():
	@warning_ignore("narrowing_conversion")
	var player_pos_2d = Vector2i(player.position.x, player.position.z)
	attack_button.spawn_adjacent_tile_highlights(player_pos_2d)

func _on_enemy_turn_triggered():
	attack_button.on_player_turn_taken()
	xp_bar.value = player.fightable.xp
	
func _on_health_updated(new_health: int, _diff: int, is_damage: bool):
	var max_health = player.fightable.max_health
	health_bar.max_value = max_health
	health_bar.value = new_health
	
	health_bar.find_child("HealthValueLabel").text = str(new_health) + "/" + str(max_health)
	
	var stats_anim: AnimationPlayer = stats.find_child("StatsAnimation")
	if stats_anim != null:
		if is_damage:
			stats_anim.play("health_damage")
			await stats_anim.animation_finished
			stats_anim.stop()
		else:
			stats_anim.play("health_heal")
			await stats_anim.animation_finished
			stats_anim.stop()

func _on_xp_updated(new_xp: int):
	print(new_xp)
	var max_xp = player.fightable.max_xp
	xp_bar.max_value = max_xp
	xp_bar.value = new_xp
	
	xp_bar.find_child("XPValueLabel").text = str(new_xp) + "/" + str(max_xp)
	
	var stats_anim: AnimationPlayer = stats.find_child("StatsAnimation")
	if stats_anim != null:
		stats_anim.play("xp_up")
		await stats_anim.animation_finished
		stats_anim.stop()

func _on_selected_cards_updated(selected_cards: Array[Card]):

	player.selected_cards = selected_cards
	
	var proposed_damage: int = AttackCalculator.calculate(player.fightable.attack, selected_cards)
	update_attack_value(proposed_damage)

	# On selected cards removed, refresh hand positions
	deck_button.update_card_poses_in_hand()



func _on_card_drawn():
	if hand.get_child_count() < player.max_hand_size:
		var drawn_card = player.deck.draw_one()
		deck_button.draw_card(drawn_card)

func trigger_fade_in():
	fade_value = 0
	fade_out = false
	fade_in = true
	
func trigger_fade_out():
	fade_value = 0
	fade_in = false
	fade_out = true

func update_floor(floor_number: int):
	floor_label.text = "%d" % floor_number
	xp_bar.value = player.fightable.xp

func on_floor_finished():
	attack_button.on_player_turn_taken()

func on_run_finished(floor_number: int):
	on_floor_finished()
	# TODO: trigger death screen

func update_attack_value(value: int):
	var stats_anim: AnimationPlayer = stats.find_child("StatsAnimation")
	if stats_anim.is_playing():
		stats_anim.stop()
	var bin_val: String = String.num_int64(value, 2).pad_zeros(CardFunctions.MAX_BIT)
	for idx in range(0, CardFunctions.MAX_BIT):
		var label: Label = attack_container.find_child("BitContainer" + str(idx + 1)).find_child("Value")
		label.text = bin_val.substr(CardFunctions.MAX_BIT - (idx + 1), 1)
		stats_anim.play("bit_change" + str(idx + 1))
		await stats_anim.animation_finished
		stats_anim.stop()
