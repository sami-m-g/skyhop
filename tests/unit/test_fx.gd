extends GutTest
## VFX: fx_* strips resolve to particle-ready textures, every FxBurst kind configures a
## real texture/material, the post pass maps themes (and aliases) to grades, and the
## ambience builds the right emitters per theme.

@warning_ignore_start("unsafe_call_argument")

const FX_IDS: Dictionary = {
	&"fx_dust": 5,
	&"fx_sparkle": 4,
	&"fx_leaf": 4,
	&"fx_pollen": 2,
	&"fx_impact": 4,
	&"fx_ring": 4,
	&"fx_spark": 3,
	&"fx_chunk": 4,
	&"fx_firefly": 2,
	&"fx_glow": 1,
	&"fx_glow_small": 1,
}


func before_each() -> void:
	FxTextures.clear()


func test_strips_match_the_manifest() -> void:
	for key: Variant in FX_IDS:
		var id := StringName(str(key))
		var expected: int = FX_IDS[key]
		assert_true(ArtRegistry.has_manifest_sprite(id), "fx.json has %s" % id)
		assert_eq(FxTextures.frame_count(id), expected, String(id))
		var strip := FxTextures.strip(id)
		assert_false(strip is AtlasTexture, "particles need a standalone texture")
		var cell := ArtRegistry.get_sprite_size(id)
		assert_eq(strip.get_width(), cell.x * expected, String(id))


func test_particle_material_animates_the_strip() -> void:
	var mat := FxTextures.particle_material(&"fx_dust")
	assert_true(mat.particles_animation)
	assert_eq(mat.particles_anim_h_frames, 5)
	assert_false(mat.particles_anim_loop)
	var glow := FxTextures.particle_material(&"fx_firefly", true)
	assert_eq(glow.blend_mode, CanvasItemMaterial.BLEND_MODE_ADD)
	assert_same(FxTextures.particle_material(&"fx_dust"), mat, "cached")


func test_unknown_fx_id_falls_back_to_one_frame() -> void:
	var strip := FxTextures.strip(&"fx_not_a_thing")
	assert_not_null(strip)
	assert_eq(FxTextures.frame_count(&"fx_not_a_thing"), 1)


func test_every_burst_kind_configures() -> void:
	for kind: int in FxBurst.Kind.values():
		var burst := FxBurst.new()
		burst.configure(kind as FxBurst.Kind)
		assert_not_null(burst.texture, "kind %d has a texture" % kind)
		assert_gt(burst.amount, 0)
		assert_true(burst.one_shot)
		assert_false(burst.local_coords, "bursts stay in world space")
		burst.free()


func test_spawn_adds_a_self_freeing_burst() -> void:
	var host := Node2D.new()
	add_child_autofree(host)
	var burst := FxBurst.spawn(host, Vector2(10, 20), FxBurst.Kind.SPARKLE, Color.RED)
	assert_not_null(burst)
	assert_eq(burst.get_parent(), host)
	assert_eq(burst.global_position, Vector2(10, 20))
	assert_true(burst.emitting)
	assert_true(burst.finished.is_connected(burst.queue_free))
	assert_null(FxBurst.spawn(null, Vector2.ZERO, FxBurst.Kind.DUST))


func test_trail_is_a_world_space_emitter() -> void:
	var shell := Node2D.new()
	add_child_autofree(shell)
	var trail := FxBurst.trail(shell)
	assert_eq(trail.get_parent(), shell)
	assert_false(trail.local_coords)
	assert_false(trail.one_shot)


func test_post_fx_grades_and_aliases() -> void:
	assert_eq(PostFx.grade_for(&"grass"), PostFx.GRADES[&"meadow"])
	assert_eq(PostFx.grade_for(&"sky"), PostFx.GRADES[&"dusk"])
	assert_eq(PostFx.grade_for(&"menu"), PostFx.GRADES[&"menu"])
	assert_eq(PostFx.grade_for(&"unknown_theme"), PostFx.GRADES[&"meadow"])
	assert_false(PostFx.scanlines_default, "CRT scanlines are off by default")


func test_post_fx_installs_on_its_layer() -> void:
	var host := Node.new()
	add_child_autofree(host)
	var post := PostFx.install(host, &"dusk")
	assert_eq(post.layer, PostFx.LAYER)
	assert_lt(post.layer, 10, "below the HUD")
	var mat := post.get_shader_material()
	assert_not_null(mat)
	assert_eq(mat.get_shader_parameter(&"scanlines"), 0.0)
	post.set_scanlines(true)
	assert_gt(mat.get_shader_parameter(&"scanlines"), 0.0)


func test_ambient_particles_per_theme() -> void:
	var meadow := AmbientParticles.create(&"grass")
	add_child_autofree(meadow)
	assert_eq(meadow.get_emitters().size(), 2)
	assert_eq(meadow.get_emitters()[0].texture, FxTextures.strip(&"fx_pollen"))
	var dusk := AmbientParticles.create(&"sky")
	add_child_autofree(dusk)
	assert_eq(dusk.get_emitters()[0].texture, FxTextures.strip(&"fx_firefly"))
	assert_lt(dusk.z_index, 0, "ambience stays behind the terrain")


func test_glow_halo_is_additive() -> void:
	var parent := Node2D.new()
	add_child_autofree(parent)
	var halo := GlowHalo.attach(parent, GlowHalo.COIN, true)
	assert_eq(halo.get_parent(), parent)
	var mat := halo.material as CanvasItemMaterial
	assert_not_null(mat)
	if mat != null:
		assert_eq(mat.blend_mode, CanvasItemMaterial.BLEND_MODE_ADD)
	assert_eq(halo.texture.get_width(), 32)
