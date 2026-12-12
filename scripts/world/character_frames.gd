class_name CharacterFrames
extends RefCounted
## Creates SpriteFrames from a generated character sheet
## (6 columns x 4 rows of 16x24: idle x2, walk x4 / down, up, left, right).

const DIRS := ["down", "up", "left", "right"]
static var _cache := {}


static func get_frames(sprite_index: int) -> SpriteFrames:
	if _cache.has(sprite_index):
		return _cache[sprite_index]
	var path := "res://assets/characters/char_%02d.png" % sprite_index
	if not ResourceLoader.exists(path):
		path = "res://assets/characters/char_01.png"
	var tex: Texture2D = load(path)
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	for r in DIRS.size():
		var idle: String = "idle_" + DIRS[r]
		var walk: String = "walk_" + DIRS[r]
		sf.add_animation(idle)
		sf.set_animation_speed(idle, 1.5)
		sf.add_animation(walk)
		sf.set_animation_speed(walk, 8.0)
		for c in 6:
			var at := AtlasTexture.new()
			at.atlas = tex
			at.region = Rect2(c * 16, r * 24, 16, 24)
			if c < 2:
				sf.add_frame(idle, at)
			else:
				sf.add_frame(walk, at)
	_cache[sprite_index] = sf
	return sf
