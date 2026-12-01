class_name CardFunctions

const MAX_BIT: int = 8

static func bsl1(damage: int):
	return damage << 1

static func bsl2(damage: int):
	return damage << 2

static func or_mask(damage: int, mask: int):
	return damage | mask

static func xor_mask(damage: int, mask: int):
	return damage ^ mask

static func bm81(damage:int):
	var out = String.num_int64(damage, 2).pad_zeros(MAX_BIT)
	var length = out.length()
	out[length-8] = "1"
	return out.bin_to_int()

static func get_card_info(card_id: String):
	match(card_id):
		"bsl1":
			return ["Bitshift Left 1", "1", "L", "Shifts the attack value 1 bit to the left."]
		"bsl2":
			return ["Bitshift Left 2", "2", "L", "Shifts the attack value 2 bits to the left."]
		"bm81":
			return ["Bitmask 8 =1", "8", "1", "Sets the 8th bit of your attack value to 1."]
		
		# TODO: Hardcoding mask to 15 for now. Add mask variety later
		
		"orm":
			return ["OR Mask 15", "15", "OR", "Applies bitwise OR against your attack value and 15."]
		"xorm":
			return ["XOR Mask 15", "15", "XOR", "Applies bitwise XOR against your attack value and 15."]
