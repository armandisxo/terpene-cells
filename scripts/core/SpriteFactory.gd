class_name SpriteFactory
extends RefCounted
## Procedural visual drawing helpers for Terpene Cells:
## Stylized Dead Cells-inspired silhouettes, rim lighting, botanical motifs, and slash arcs.


static func draw_cannabis_leaf(canvas: CanvasItem, center: Vector2, radius: float, color: Color, outline: Color = Color(0.05, 0.09, 0.06, 0.9)) -> void:
	var angles: Array[float] = [-PI * 0.5, -PI * 0.75, -PI * 0.25, -PI * 0.95, -PI * 0.05, PI * 0.80, PI * 0.20]
	var lengths: Array[float] = [1.0, 0.82, 0.82, 0.62, 0.62, 0.36, 0.36]
	for i in range(angles.size()):
		var a: float = angles[i]
		var l: float = radius * lengths[i]
		var tip: Vector2 = center + Vector2(cos(a), sin(a)) * l
		var perp: Vector2 = Vector2(-sin(a), cos(a)) * (l * 0.20)
		var mid: Vector2 = center + Vector2(cos(a), sin(a)) * (l * 0.45)
		var poly: PackedVector2Array = PackedVector2Array([
			center,
			mid + perp,
			tip,
			mid - perp,
		])
		canvas.draw_colored_polygon(poly, color)
		canvas.draw_polyline(PackedVector2Array([center, mid + perp, tip, mid - perp, center]), outline, 1.0)
	# Stem
	canvas.draw_line(center, center + Vector2(0, radius * 0.45), color.darkened(0.25), maxf(1.2, radius * 0.12))


static func draw_beheaded_cultivator(
	canvas: CanvasItem,
	facing: int,
	anim_time: float,
	state: String,
	velocity: Vector2,
	flash_white: bool,
	parry_active: bool,
	scarf_points: Array[Vector2],
	weapon_color: Color
) -> void:
	var f: float = float(facing)
	var body_col: Color = Color.WHITE if flash_white else Color(0.18, 0.24, 0.32)
	var tunic_col: Color = Color.WHITE if flash_white else Color(0.24, 0.42, 0.30)
	var sash_col: Color = Color.WHITE if flash_white else Color(0.95, 0.72, 0.22)
	var head_flame: Color = Color.WHITE if flash_white else Color(0.38, 0.96, 0.56)
	var eye_col: Color = Color(1.0, 0.92, 0.36)

	# Flowing Dead Cells-style scarf behind body
	if scarf_points.size() >= 2:
		for i in range(scarf_points.size() - 1):
			var w: float = lerpf(3.5, 1.2, float(i) / float(scarf_points.size()))
			var sc: Color = Color(0.92, 0.24, 0.32) if not flash_white else Color.WHITE
			canvas.draw_line(scarf_points[i], scarf_points[i + 1], sc, w)

	# Rolling silhouette
	if state == "roll":
		var spin: float = anim_time * 24.0 * f
		canvas.draw_circle(Vector2(0, -10), 9.0, tunic_col)
		canvas.draw_arc(Vector2(0, -10), 9.5, spin, spin + PI * 1.2, 10, head_flame, 2.2)
		canvas.draw_circle(Vector2(cos(spin) * 4.0, -10 + sin(spin) * 4.0), 3.0, sash_col)
		return

	# Dive slam aura
	if state == "slam":
		var tri: PackedVector2Array = PackedVector2Array([
			Vector2(-10, -24),
			Vector2(10, -24),
			Vector2(0, 4),
		])
		canvas.draw_colored_polygon(tri, Color(0.98, 0.78, 0.24, 0.45))

	var run_cycle: float = sin(anim_time * 16.0) if absf(velocity.x) > 15.0 and state == "move" else 0.0
	var bob: float = absf(run_cycle) * -1.8 if state == "move" else sin(anim_time * 4.0) * 0.8

	# Legs
	var left_leg: Vector2 = Vector2(-3.0 + run_cycle * 5.0, 0.0)
	var right_leg: Vector2 = Vector2(3.0 - run_cycle * 5.0, 0.0)
	canvas.draw_line(Vector2(-2, -9 + bob), left_leg, body_col, 2.8)
	canvas.draw_line(Vector2(2, -9 + bob), right_leg, body_col.darkened(0.15), 2.8)

	# Torso & botanical cloak
	var torso: PackedVector2Array = PackedVector2Array([
		Vector2(-5.5, -18 + bob),
		Vector2(5.5, -18 + bob),
		Vector2(6.5, -7 + bob),
		Vector2(-6.5, -7 + bob),
	])
	canvas.draw_colored_polygon(torso, tunic_col)
	# Rim highlight (Dead Cells 2D lighting vibe)
	canvas.draw_line(Vector2(5.5 * f, -18 + bob), Vector2(6.0 * f, -8 + bob), head_flame.lightened(0.2), 1.2)
	# Belt / sash
	canvas.draw_rect(Rect2(-6, -11 + bob, 12, 2.5), sash_col)

	# Glowing terpene-flame head (homage to The Beheaded, crowned with tiny leaf flames!)
	var head_center: Vector2 = Vector2(f * 1.0, -22.5 + bob)
	var flicker: float = sin(anim_time * 19.0) * 1.2
	canvas.draw_circle(head_center, 6.2, Color(head_flame.r, head_flame.g, head_flame.b, 0.25))
	canvas.draw_circle(head_center, 4.8, Color(0.08, 0.14, 0.10) if not flash_white else Color.WHITE)
	# Flame leaf plumes
	var plume1: PackedVector2Array = PackedVector2Array([
		head_center + Vector2(-3, -2),
		head_center + Vector2(-f * 3.0, -9.5 + flicker),
		head_center + Vector2(1.5, -3),
	])
	var plume2: PackedVector2Array = PackedVector2Array([
		head_center + Vector2(-1, -3),
		head_center + Vector2(f * 1.5, -11.0 - flicker * 0.7),
		head_center + Vector2(3.5, -2),
	])
	canvas.draw_colored_polygon(plume1, head_flame.darkened(0.15))
	canvas.draw_colored_polygon(plume2, head_flame)
	# Bright glowing single eye (Beheaded signature!)
	canvas.draw_circle(head_center + Vector2(f * 2.1, -0.5), 1.5, eye_col)

	# Weapon held at side when idle/moving
	if state != "attack":
		var hand: Vector2 = Vector2(f * 5.0, -13.0 + bob)
		canvas.draw_line(hand, hand + Vector2(-f * 9.0, -6.0), weapon_color, 2.4)
		canvas.draw_line(hand, hand + Vector2(-f * 9.0, -6.0), Color.WHITE, 0.8)

	# Active parry buckler arc
	if parry_active:
		var arc_center: Vector2 = Vector2(f * 10.0, -14.0)
		var start_a: float = -PI * 0.45 if facing > 0 else PI * 0.55
		var end_a: float = PI * 0.45 if facing > 0 else PI * 1.45
		canvas.draw_arc(arc_center, 14.0, start_a, end_a, 14, Color(0.84, 0.62, 1.0, 0.95), 3.4)
		canvas.draw_arc(arc_center, 11.0, start_a, end_a, 12, Color.WHITE, 1.4)


static func draw_slash_arc(canvas: CanvasItem, facing: int, combo_step: int, progress: float, reach: float, color: Color) -> void:
	var f: float = float(facing)
	var alpha: float = clampf(1.0 - progress * 0.9, 0.0, 1.0)
	var origin: Vector2 = Vector2(f * 6.0, -14.0)
	var base_a: float = 0.0 if facing > 0 else PI
	var spread: float = 1.25 if combo_step < 3 else 1.65
	var start_a: float = base_a - spread * 0.65
	var end_a: float = base_a + spread * 0.65
	if combo_step == 2:
		var tmp: float = start_a
		start_a = end_a
		end_a = tmp
	var r: float = reach * lerpf(0.75, 1.08, progress)
	var outer_col: Color = Color(color.r, color.g, color.b, alpha * 0.95)
	var inner_col: Color = Color(1.0, 1.0, 0.92, alpha)
	canvas.draw_arc(origin, r, minf(start_a, end_a), maxf(start_a, end_a), 14, outer_col, 7.5 if combo_step == 3 else 5.0)
	canvas.draw_arc(origin, r * 0.86, minf(start_a, end_a), maxf(start_a, end_a), 12, inner_col, 2.2)


static func draw_weapon_vfx(canvas: CanvasItem, weapon_id: String, facing: int, combo_step: int, progress: float, reach: float, color: Color) -> void:
	var f: float = float(facing)
	var alpha: float = clampf(1.0 - progress * 0.88, 0.0, 1.0)
	var origin: Vector2 = Vector2(f * 8.0, -14.0)

	if weapon_id == "hash_hammer":
		# Charas Press Hammer: expanding purple Indica shockwave ring + ground slam sparks
		var impact: Vector2 = Vector2(f * (reach * 0.72), -4.0)
		var ring_r: float = lerpf(8.0, reach * 0.95, progress)
		canvas.draw_arc(impact, ring_r, 0.0, TAU, 20, Color(0.72, 0.36, 1.0, alpha * 0.95), 5.0 if combo_step == 3 else 3.5)
		canvas.draw_arc(impact, ring_r * 0.68, 0.0, TAU, 16, Color(0.95, 0.76, 1.0, alpha * 0.85), 2.0)
		for i in range(5):
			var ang: float = -PI + (float(i) / 4.0) * PI
			var spark_p: Vector2 = impact + Vector2(cos(ang), sin(ang) * 0.65) * (ring_r * 1.05)
			canvas.draw_circle(spark_p, 2.4 * alpha, Color(0.94, 0.72, 1.0, alpha))
		return

	if weapon_id == "dab_scythe":
		# Amber Rosin Scythe: molten orange-amber dripping crescent arc + glowing droplets
		var base_a: float = 0.0 if facing > 0 else PI
		var spread: float = 1.45 if combo_step < 3 else 1.85
		var start_a: float = base_a - spread * 0.65
		var end_a: float = base_a + spread * 0.65
		var r: float = reach * lerpf(0.78, 1.12, progress)
		canvas.draw_arc(origin, r, start_a, end_a, 16, Color(1.0, 0.46, 0.12, alpha * 0.95), 8.0 if combo_step == 3 else 5.5)
		canvas.draw_arc(origin, r * 0.88, start_a, end_a, 14, Color(1.0, 0.86, 0.30, alpha), 2.8)
		for i in range(4):
			var t: float = float(i) / 3.0
			var a: float = lerpf(start_a, end_a, t)
			var drop_p: Vector2 = origin + Vector2(cos(a), sin(a)) * r + Vector2(0.0, progress * (8.0 + float(i) * 3.0))
			canvas.draw_circle(drop_p, 2.6 * alpha, Color(1.0, 0.74, 0.18, alpha))
		return

	if weapon_id == "ganja_glaive":
		# Blue Mountain Glaive: piercing emerald-teal lance beam + wind streak rings
		var tip_x: float = f * reach * lerpf(0.55, 1.18, progress)
		var base_p: Vector2 = Vector2(f * 4.0, -14.0)
		var tip_p: Vector2 = Vector2(tip_x, -14.0)
		canvas.draw_line(base_p, tip_p, Color(0.18, 0.96, 0.68, alpha * 0.92), 6.0 if combo_step == 3 else 4.2)
		canvas.draw_line(base_p, tip_p, Color(0.86, 1.0, 0.94, alpha), 2.0)
		var tip_tri: PackedVector2Array = PackedVector2Array([
			tip_p + Vector2(f * 9.0, 0.0),
			tip_p + Vector2(-f * 5.0, -6.0),
			tip_p + Vector2(-f * 5.0, 6.0),
		])
		canvas.draw_colored_polygon(tip_tri, Color(0.32, 1.0, 0.78, alpha))
		var ring_p: Vector2 = Vector2(f * reach * lerpf(0.25, 0.85, progress), -14.0)
		canvas.draw_arc(ring_p, 7.0 + progress * 6.0, -PI * 0.5, PI * 0.5, 10, Color(0.55, 1.0, 0.85, alpha * 0.8), 1.8)
		return

	if weapon_id == "kush_cleaver":
		# Kush Cleaver: twin golden-lime curved sickle sweep with speed afterimage arc
		var base_a: float = 0.0 if facing > 0 else PI
		var spread: float = 1.35 if combo_step < 3 else 1.75
		var start_a: float = base_a - spread * 0.65
		var end_a: float = base_a + spread * 0.65
		var r1: float = reach * lerpf(0.74, 1.06, progress)
		var r2: float = reach * lerpf(0.56, 0.86, progress)
		canvas.draw_arc(origin, r1, start_a, end_a, 14, Color(0.98, 0.84, 0.24, alpha * 0.95), 6.0 if combo_step == 3 else 4.4)
		canvas.draw_arc(origin, r2, start_a + 0.14, end_a - 0.14, 12, Color(0.46, 0.98, 0.44, alpha * 0.88), 3.2)
		canvas.draw_arc(origin, r1 * 0.92, start_a, end_a, 12, Color(1.0, 1.0, 0.92, alpha), 1.8)
		return

	draw_slash_arc(canvas, facing, combo_step, progress, reach, color)



static func make_radial_glow_texture(size: int = 64) -> ImageTexture:
	var img: Image = Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half: float = float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var d: float = Vector2(float(x) - half + 0.5, float(y) - half + 0.5).length() / half
			var a: float = pow(clampf(1.0 - d, 0.0, 1.0), 2.2)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


static func make_lit_canvas_texture(diffuse_path: String, normal_path: String) -> CanvasTexture:
	var ct: CanvasTexture = CanvasTexture.new()
	var diff: Texture2D = ResourceLoader.load(diffuse_path) as Texture2D
	var nrm: Texture2D = ResourceLoader.load(normal_path) as Texture2D
	if diff:
		ct.diffuse_texture = diff
	if nrm:
		ct.normal_texture = nrm
	ct.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return ct

