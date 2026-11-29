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
			return ["Bitshift Left 1", "1", "L"]
		"bsl2":
			return ["Bitshift Left 2", "2", "L"]
		"bm81":
			return ["Bitmask 8 =1", "8", "1"]
		
		# TODO: Hardcoding mask to 15 for now. Add mask variety later
		
		"orm":
			return ["OR Mask 15", "15", "OR"]
		"xorm":
			return ["XOR Mask 15", "15", "XOR"]
