class_name Fightable
extends RefCounted

var max_health: int
var health: int
var attack: int
var defence: int
var mult: float
var xp: int
var max_xp: int

signal health_updated(new_health: int, diff: int, is_damage: bool)
signal xp_updated(new_xp: int)
signal dead

func _init(
	resHealth: int,
	resAttack: int,
	resDefence: int,
	resMult: float,
	resXp: int,
	resMaxXp: int,
	) -> void:
	self.max_health = resHealth
	self.health = max_health
	self.attack = resAttack
	self.defence = resDefence
	self.mult = resMult
	self.max_xp = resMaxXp
	self.xp = resXp

func death_check() -> bool:
	return self.health <= 0

func receive_damage(amount: int):
	# Basic implementation of defence metric, subject to change.
	# This will subtract the defence from the incoming attack,
	# but the damage blocked is capped at half of the incoming attack damage
	var processed_amount = amount - min(self.defence, amount / 2)

	self.health -= min(self.health, processed_amount)
	
	health_updated.emit(self.health, processed_amount, true)
	if death_check():
		dead.emit()

func rank_up(factor):
	self.max_health *= ceil(1 + factor)
	self.health *= ceil(1 + factor)
	self.attack *= ceil(1 + factor)
	self.defence *= ceil(1 + factor)
	self.mult *= 1 + factor
	self.xp *= 1 + factor
	
