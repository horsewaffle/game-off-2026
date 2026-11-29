extends Control

var player: PlayerController

@onready
var health_bar: ProgressBar = $"PlayerUIBottom/PlayerStatsContainer/StatsVBox/HealthBar"

@onready
var xp_bar: ProgressBar = $"PlayerUIBottom/PlayerStatsContainer/StatsVBox/XPBar"

@onready
var hand: HandController = $"PlayerUIBottom/DrawnCardsContainer"

@onready
var attack_button = $AttackButtonPanel/AttackButton

@onready
var deck_button = $"PlayerUIBottom/DeckContainer/Button"

@onready
var floor_label: Label = $FloorLabel

@onready
var damage_label: Label = $DamagePanel/DamageLabel

# TODO: Better way to propagate this than just passing it up?
signal ui_attack_prepared(target_pos: Vector2i)

func init_stats(player_ref: PlayerController):
	player = player_ref
	player.enemy_turn_triggered.connect(_on_enemy_turn_triggered)
	
	health_bar.max_value = player.fightable.max_health
	health_bar.value = player.fightable.health
	xp_bar.value = player.fightable.xp
	damage_label.text = str(player.fightable.attack)
	
	player.fightable.health_updated.connect(_on_health_update)
	
	hand.selected_cards_updated.connect(_on_selected_cards_updated)

	player.attack_completed.connect(hand.consume_selected_cards.bind(player.deck))
	
# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	attack_button.ui_attack_prepared.connect(_on_ui_attack_prepared)
	attack_button.attack_button_pressed.connect(_on_attack_button_pressed)
	
	deck_button.card_drawn.connect(_on_card_drawn)
	

	
func _process(_delta):
	attack_button.disabled = !player.can_take_action
	
func _on_ui_attack_prepared(target_pos: Vector2i):
	ui_attack_prepared.emit(target_pos)
	
func _on_attack_button_pressed():
	@warning_ignore("narrowing_conversion")
	var player_pos_2d = Vector2i(player.position.x, player.position.z)
	attack_button.spawn_adjacent_tile_highlights(player_pos_2d)

func _on_enemy_turn_triggered():
	attack_button.on_player_turn_taken()
	xp_bar.value = player.fightable.xp
	
func _on_health_update(new_health: int):
	health_bar.max_value = player.fightable.max_health
	health_bar.value = new_health

func _on_selected_cards_updated(selected_cards: Array[Card]):
	player.selected_cards = selected_cards
	
	var proposed_damage: int = AttackCalculator.calculate(player.fightable.attack, selected_cards)
	damage_label.text = str(proposed_damage)



func _on_card_drawn():
	if hand.get_child_count() < player.max_hand_size:
		var drawn_card = player.deck.draw_one()
		deck_button.draw_card(drawn_card)

func update_floor(floor_number: int):
	floor_label.text = "Floor %d" % floor_number
	xp_bar.value = player.fightable.xp

func clear_floor_targets():
	attack_button.on_player_turn_taken()

func on_run_finished(floor_number: int):
	clear_floor_targets()
	floor_label.text = "Run ended on floor %d" % floor_number
