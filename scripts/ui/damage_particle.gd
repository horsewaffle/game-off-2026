class_name DamageParticle
extends Label3D

var velocity: Vector3 = Vector3(0, 0, 0)
var counter: float = 0.0
var enabled: bool = false

func init_particle(
	particle_text: String,
	colour: Color,
	pos: Vector3,
	vel: Vector3,
	ttl: float,
):
	self.text = particle_text
	self.modulate = colour
	self.position = pos
	self.velocity = vel
	self.counter = ttl
	
	enabled = true

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	if enabled and counter <= 0.0:
		self.queue_free()
		
	counter -= delta
	velocity += delta * Vector3(0, -9.8, 0)
	self.position += delta * velocity
