extends Node2D
class_name Character

# ── Données visuelles ─────────────────────────────────────

@onready var sprite        : TextureRect   = $pivot/HerosTexture1
@onready var pivot                         = $pivot
@onready var arrow                         = $Arrow
## Marqueurs anatomiques pour les VFX — nœuds Node2D enfants de HerosTexture1



var hp_Jauge        : ProgressBar
var LustProgressBar : ProgressBar
var hornyJauge
var buff_bar        : HBoxContainer   # référence au HBoxContainer dans CharaUi
const MAX_EQUIPMENT = 2

# ── État ──────────────────────────────────────────────────
var taunted_by     : Character    = null
var taunt_duration : int          = 0
## Pose imposée par un kink à lust max (cf. LustBreak), tant que la lust
## reste au max.
var lust_pose_texture : Texture2D = null
var buffs          : Array[Buff]  = []
var _current_slot  : PositionSlot = null
var CharaScale     : Vector2      = Vector2(1.0, 1.0)
var dead           : bool         = false
var buff_icons     : Array        = []
var skills         : Array[Skill] = []
var combat_manager : CombatManager = null
var dotsActions    : Array[TextureRect]
var stunned : bool = false
var surprise : bool = false
# ── VFX constants ─────────────────────────────────────────
const HornyEffectScene  := preload("res://actions/damageEffect/charmed-particules.tscn")
const DamageEffectScene := preload("res://actions/damageEffect/HitVFX.tscn")
const healEffectScene   := preload("res://actions/damageEffect/HealVFX.tscn")
const MissEffectScene   := preload("res://actions/damageEffect/miss_vfx.tscn")
const DebuffEffectScene := preload("res://actions/damageEffect/debuffVfx.tscn")
const BonkEffectScene   := preload("res://actions/damageEffect/bonkVFX.tscn")
const hornyPart         := preload("res://actions/damageEffect/horny_particules.tscn")
const stunPart          := preload("res://actions/skillEffects/FX/Scene/stun_Fx.tscn")
const buffui            := preload("res://UI/buffUi.tscn")

var StunParticule  : SkillFX
var hornyParticules

# ── Signaux ───────────────────────────────────────────────
signal target_selected()
signal skill_animation_started
signal skill_animation_finished

# ── Divers ────────────────────────────────────────────────
var is_targetable  : bool      = false
var exclamation    : TextureRect
var CharaColor                 = Color(1.0, 1.0, 1.0, 1.0)
var acte_twice     : bool      = false
var exibBonusAtt               = 0
var CharaGrab      : Character = null
## Allié devant lequel ce personnage s'interpose : les attaques simples qui
## le visent sont redirigées sur nous (cf. InterceptEffect, et la
## redirection dans Skill.use()). Le compteur descend à chaque fin de tour
## du protecteur.
var protecting     : Character = null
var protect_turns  : int       = 0
var current_bark   : Bark      = null
@export var characterData : CharacterData
var current_skill  : Skill     = null
var cam            : Camera
var ShadowBackground : Sprite2D
var getattacked    : bool      = false:
	set(value):
		getattacked = value
		_update_lust_fx_visibility()
var attacking      : bool      = false
## Déplacements en cours d'une position à une autre (PositionSlot.assign_character).
var travels        : int       = 0
var turncount      : int       = 0

# ── Variables d'animation ─────────────────────────────────
var start_pos
var normal_size
var attack_pos      : Vector2
var target_pos      : Vector2
var start_target_pos: Vector2
var outline         : TextureRect

var _missed_targets: Array[Character] = []
# ═══════════════════════════════════════════════════════════
#  INIT
# ═══════════════════════════════════════════════════════════

func set_current_slot(value): _current_slot = value
func get_current_slot(): return _current_slot

## Décalage vers le bas des images et des repères (tête, torse), pour que
## les pieds restent au sol malgré l'échelle réduite (cf. CharaSize).
var foot_shift := 0.0

func _shift_to_ground() -> void:
	foot_shift = CharaSize.foot_y(pivot, sprite) * (1.0 / CharaSize.FACTOR - 1.0)
	for c in get_children():
		if c == arrow:
			CharaSize.move_arrow(arrow, Vector2(0, foot_shift))
		elif c is Node2D or c is Control:
			c.position.y += foot_shift


func _ready():
	_shift_to_ground()
	cam = get_viewport().get_camera_2d()
	arrow.visible = false
	var mat := ShaderMaterial.new()
	mat.shader = load("res://characters/character_outline.gdshader")
	sprite.material = mat
	(sprite.material as ShaderMaterial).set_shader_parameter("enabled", false)
	
	if !characterData.is_player_controlled :
		(sprite.material as ShaderMaterial).set_shader_parameter("outline_direction",  Vector2(0.0, -5.0))
	if characterData:
		
		sprite.texture     = characterData.portrait_texture
		_updateSkills(characterData.skill_resources)
	else:
		push_warning("CharacterData non assignée pour %s" % name)

	await get_tree().process_frame

	if not characterData.is_player_controlled and combat_manager.gm.teamCorrupted == false:
		sprite.flip_h   = true
	if characterData.inquisition :
		sprite.flip_h   = false
	else:
		hornyParticules = hornyPart.instantiate()
		#print("horny particules spawn for " + characterData.Charaname)
		add_child(hornyParticules)
		hornyParticules.position.y += characterData.headPosition.y + foot_shift
		hornyParticules.setParticulesAlpha(0.0)
		if _frenzy_fx != null:
			_set_lust_mist_behind(true)

	for buff in characterData.buffs:
		add_buff(buff)
	characterData.buffs.clear()
	# Bonus de camp valables plusieurs combats : rejoués à chaque combat,
	# sans limite de tours (décomptés en fin de combat par le CombatManager).
	for fb in characterData.fight_buffs:
		var b: Buff = fb.duplicate()
		b.duration = 999
		add_buff(b)
	for buff in buffs:
		buff.apply_to(self.characterData)


## Compétences déjà créées pendant ce combat, par fichier. Changer de masque
## (ChangeSkill) reprend les mêmes au lieu d'en refaire des neuves : leur
## recharge est gardée, et continue de passer quand le masque est rangé.
var skill_pool: Dictionary = {}

func _updateSkills(updated_skills: Array[Resource]):
	skills.clear()
	for s in updated_skills:
		if s == null:
			push_error("Une ressource de compétence est nulle dans %s" % name)
			continue
		var key = s.resource_path if s.resource_path != "" else s
		var is_new := not skill_pool.has(key)
		if is_new:
			skill_pool[key] = s.duplicate()
		var inst = skill_pool[key]
		inst.owner = self
		var base_cd    = s.cooldown
		var reduced_cd = max(0, base_cd - get_equipement_cooldown_reduction_for(inst))
		inst.cooldown  = reduced_cd
		if is_new and inst.starts_on_cooldown:
			inst.current_cooldown = reduced_cd
		skills.append(inst)


# ═══════════════════════════════════════════════════════════
#  STATS
# ═══════════════════════════════════════════════════════════

func update_stats():
	if not characterData:
		return
	if StunParticule and not characterData.stun:
		StunParticule.remove()
		StunParticule = null

	# Base + kinks + buffs de combat + équipement (CharacterData.recompute_stats).
	characterData.recompute_stats(buffs)


func get_equipement_cooldown_reduction_for(skill: Skill) -> int:
	var reduction := 0
	if not characterData:
		return reduction
	for eq in characterData.equipped_items:
		reduction += eq.global_cooldown_reduction
		if skill.name in eq.skill_specific_cooldown:
			reduction += eq.skill_specific_cooldown[skill.name]
	return reduction


func refresh_stats_from_equipment():
	# Garde kinks et buffs en cours : seules les stats finales sont affichées.
	characterData.recompute_stats(buffs)


# ═══════════════════════════════════════════════════════════
#  BUFFS
# ═══════════════════════════════════════════════════════════

## `source` : le personnage qui pose le buff. S'il le pose sur lui-même
## pendant son propre tour, l'échelle ne baissera pas à la fin de ce tour.
func add_buff(buff: Buff, source: Character = null):
	var new_buff: Buff = buff.duplicate()
	var self_cast: bool = source == self and combat_manager != null \
			and combat_manager.get("current_character") == self

	if new_buff.is_ladder():
		var key := new_buff.ladder_key()
		var dir := new_buff.direction()
		for i in buffs.size():
			var cur: Buff = buffs[i]
			if cur.is_ladder() and cur.ladder_key() == key:
				var lvl := Buff.next_level(cur.level, dir, new_buff.strength())
				if lvl == 0:
					remove_buff_at(i)   # buff et debuff se sont annulés
				else:
					# L'icône et le nom suivent le sens de l'échelle.
					if signi(lvl) == dir:
						cur.icon = new_buff.icon
						cur.name = new_buff.name
						cur.description = new_buff.description
					cur.set_level(lvl)
					cur.fresh = cur.fresh or self_cast
					if i < buff_icons.size() and is_instance_valid(buff_icons[i]):
						buff_icons[i].updatebuff(cur)
				update_stats()
				print("buff %s → niveau %d sur %s" % [key, lvl, characterData.Charaname])
				return
		# Buff déjà monté hors combat (camp) : il arrive à son niveau.
		if new_buff.level != 0 and signi(new_buff.level) == dir:
			new_buff.set_level(new_buff.level)
		else:
			new_buff.set_level(Buff.next_level(0, dir, new_buff.strength()))
		new_buff.fresh = self_cast
	else:
		# État binaire : le dernier appliqué remplace le précédent.
		var bkey := new_buff.binary_key()
		for i in range(buffs.size() - 1, -1, -1):
			if not buffs[i].is_ladder() and buffs[i].fights_left == 0 \
					and new_buff.fights_left == 0 and buffs[i].binary_key() == bkey:
				remove_buff_at(i)

	buffs.append(new_buff)

	# S'assure que buff_bar est résolu avant d'instancier l'icône
	if buff_bar == null and _current_slot != null and _current_slot.CharaUI != null:
		buff_bar = _current_slot.CharaUI.get_buff_bar()

	var icon = buffui.instantiate()
	if buff_bar:
		buff_bar.add_child(icon)
	buff_icons.append(icon)
	icon.updatebuff(new_buff)
	update_stats()
	print("add buff " + buff.name + " to " + characterData.Charaname)


## Fin du tour du personnage : chaque échelle perd un niveau (sauf celles
## qu'il vient de monter lui-même), les états binaires perdent un tour.
func update_buffs() -> void:
	for i in range(buffs.size() - 1, -1, -1):
		var buff: Buff = buffs[i]
		if buff.is_energy():
			continue   # ne s'use pas avec les tours (cf. consume_energy)
		if buff.is_ladder():
			if buff.fresh:
				buff.fresh = false
			else:
				buff.set_level(buff.level - signi(buff.level))
			if buff.level == 0:
				remove_buff_at(i)
				continue
		elif buff.status_text == "":
			buff.duration -= 1
			if buff.duration <= 0:
				remove_buff_at(i)
				continue
		if i < buff_icons.size() and is_instance_valid(buff_icons[i]):
			buff_icons[i].refresh()
	# precision et immobilized sont recalculés par update_stats() via apply_to()
	update_stats()


## Dégâts du prochain stack d'énergie (0 = pas d'énergie).
func energy_damage() -> int:
	for buff in buffs:
		if buff.is_energy():
			return buff.amount
	return 0


## Dépense un stack d'énergie et renvoie ses dégâts (0 = pas d'énergie).
func consume_energy() -> int:
	for i in buffs.size():
		var buff: Buff = buffs[i]
		if not buff.is_energy():
			continue
		var dmg := buff.amount
		buff.set_level(buff.level - 1)
		if buff.level <= 0:
			remove_buff_at(i)
		elif i < buff_icons.size() and is_instance_valid(buff_icons[i]):
			buff_icons[i].refresh()
		return dmg
	return 0


func remove_buff_at(index: int):
	var buff = buffs[index]
	buffs.remove_at(index)
	if index < buff_icons.size():
		var icon = buff_icons[index]
		buff_icons.remove_at(index)
		# L'icône a pu être libérée ailleurs (ancienne version du nettoyage
		# des morts) : on ne la libère qu'une fois.
		if is_instance_valid(icon):
			icon.queue_free()
	print("remove buff " + buff.name)


## Les icônes de buff vivent dans la BuffBar du SLOT, pas dans le
## personnage. Quand il change de slot (avancée, échange), elles doivent le
## suivre : restées dans l'ancienne barre, elles s'affichaient sous le
## mauvais personnage et étaient libérées avec lui.
func attach_buff_bar(new_bar: HBoxContainer) -> void:
	if new_bar == null or new_bar == buff_bar:
		return
	for icon in buff_icons:
		if is_instance_valid(icon):
			icon.reparent(new_bar, false)
	buff_bar = new_bar
	# La barre d'un slot a pu être masquée par l'animation d'attaque de son
	# précédent occupant (animate_attack la cache, after_skilluse ne réaffiche
	# que la barre ACTUELLE de la cible). Sa visibilité suit donc celle de
	# son nouveau propriétaire : visible, sauf s'il est lui-même en pleine
	# animation — after_skilluse la rallumera.
	# On ne touche pas à l'ancienne barre : lors d'un échange, elle devient
	# celle de l'autre personnage, qui règle lui-même sa visibilité.
	new_bar.visible = not (attacking or getattacked)


## Libère les icônes de CE personnage uniquement (mort, fuite…).
func clear_buff_icons() -> void:
	for icon in buff_icons:
		if is_instance_valid(icon):
			icon.queue_free()
	buff_icons.clear()


func get_stat(stat_enum: int) -> int:
	var base_value = 0
	match stat_enum:
		Buff.Stat.ATTACK:   base_value = characterData.base_attack
		Buff.Stat.DEFENSE:  base_value = characterData.base_defense
		Buff.Stat.SPEED:    base_value = characterData.base_initiative
		_: print("Stat inconnue : ", stat_enum)
	for buff in buffs:
		if buff.stat == stat_enum:
			base_value += buff.amount
	return base_value


func process_taunt():
	if taunt_duration > 0:
		taunt_duration -= 1
		if taunt_duration <= 0:
			taunted_by = null


# ═══════════════════════════════════════════════════════════
#  UI
# ═══════════════════════════════════════════════════════════

## Debuff « Frenzy » affiché tant que la lust est au max (100) : le
## personnage perd le contrôle (CombatManager, « Horniness max »).
const FRENZY_ICON := preload("res://UI/UI buffs/UI_debuff_FRENZY.png")
const FRENZY_NAME := "Frenzy"

func _sync_frenzy() -> void:
	if characterData == null:
		return
	var on := characterData.current_horniness >= 100
	var idx := -1
	for i in buffs.size():
		if buffs[i].name == FRENZY_NAME and buffs[i].status_text != "":
			idx = i
			break
	if on and idx < 0:
		var b := Buff.new()
		b.name = FRENZY_NAME
		b.stat = Buff.Stat.OTHER
		b.amount = 0
		b.duration = 1
		b.icon = FRENZY_ICON
		b.description = "The character loses control."
		b.status_text = "The character loses control."
		add_buff(b)
	elif not on and idx >= 0:
		remove_buff_at(idx)
	_sync_frenzy_fx(on)


## Halo de charme (FX_charm001 _under) DERRIÈRE la tête tant que le
## personnage a perdu le contrôle (lust au max). Oscille et pulse.
const FRENZY_FX_TEX := preload("res://actions/skillEffects/FX/FX_charm001 _under.png")
## Taille du halo (échelle de l'image 1024 px).
const FRENZY_FX_SCALE := 0.2
## Respiration du halo : il grandit puis rétrécit de cette part (0.15 = ±15 %).
const FRENZY_FX_BREATH := 0.15
## Durée (s) d'un agrandissement, puis d'un rétrécissement.
const FRENZY_FX_BREATH_TIME := 0.8
## Balancement du halo (radians, de chaque côté).
const FRENZY_FX_SWAY := 0.04
var _frenzy_fx: Sprite2D = null

## Centre de la tête, dans le repère du personnage. headPosition.x ne tombe
## pas dessus : on part de l'axe du personnage, corrigé par frenzy_offset.
func head_center() -> Vector2:
	var off := characterData.frenzy_offset
	# Sens habituel : seuls les ennemis (hors Inquisition) sont retournés.
	var usual := not characterData.is_player_controlled and not characterData.inquisition
	if sprite.flip_h != usual:
		off.x = -off.x
	return Vector2(off.x, characterData.headPosition.y + off.y + foot_shift)


func _sync_frenzy_fx(on: bool) -> void:
	if on and _frenzy_fx == null:
		var fx := Sprite2D.new()
		fx.name = "FrenzyFX"
		fx.texture = FRENZY_FX_TEX
		fx.position = head_center()
		fx.scale = Vector2.ONE * FRENZY_FX_SCALE * 0.6
		fx.modulate.a = 0.0
		add_child(fx)
		move_child(fx, 0)   # dessiné avant le sprite : sous la tête
		_frenzy_fx = fx
		_update_lust_fx_visibility()
		_set_lust_mist_behind(true)
		var t_in := fx.create_tween().set_parallel(true)
		t_in.tween_property(fx, "modulate:a", 1.0, 0.35)
		t_in.tween_property(fx, "scale", Vector2.ONE * FRENZY_FX_SCALE, 0.35) 				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		# Une fois apparu, il grandit et rétrécit en boucle.
		t_in.chain().tween_callback(func():
			var breath := fx.create_tween().set_loops()
			for k in [1.0 + FRENZY_FX_BREATH, 1.0 - FRENZY_FX_BREATH]:
				breath.tween_property(fx, "scale", Vector2.ONE * FRENZY_FX_SCALE * k,
						FRENZY_FX_BREATH_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT))
		var sway := fx.create_tween().set_loops()
		sway.tween_property(fx, "rotation", FRENZY_FX_SWAY, 1.6).set_trans(Tween.TRANS_SINE)
		sway.tween_property(fx, "rotation", -FRENZY_FX_SWAY, 1.6).set_trans(Tween.TRANS_SINE)
		var pulse := fx.create_tween().set_loops()
		pulse.tween_property(fx, "self_modulate:a", 0.7, 0.9).set_trans(Tween.TRANS_SINE)
		pulse.tween_property(fx, "self_modulate:a", 1.0, 0.9).set_trans(Tween.TRANS_SINE)
	elif not on and _frenzy_fx != null:
		var fx := _frenzy_fx
		_frenzy_fx = null
		_set_lust_mist_behind(false)
		if is_instance_valid(fx):
			var t_out := fx.create_tween()
			t_out.tween_property(fx, "modulate:a", 0.0, 0.3)
			t_out.tween_callback(fx.queue_free)


## La brume de lust passe devant le personnage ; pendant la Frenzy elle
## voilait le visage : elle rejoint alors le halo, derrière lui.
## Brume et halo de lust cachés tant que le personnage est la cible d'une
## action (agrandi au centre) ; rendus une fois revenu à sa place.
func _update_lust_fx_visibility() -> void:
	for fx in [hornyParticules, _frenzy_fx]:
		if is_instance_valid(fx):
			fx.visible = not getattacked


func _set_lust_mist_behind(behind: bool) -> void:
	if not is_instance_valid(hornyParticules):
		return
	hornyParticules.z_index = 0 if behind else 40
	move_child(hornyParticules, 0 if behind else -1)


func update_ui():
	if hp_Jauge == null and _current_slot != null:
		_current_slot.Set_CharaUI()
		hp_Jauge    = _current_slot.CharaUI.getHpbar()
		hornyJauge  = _current_slot.CharaUI.get_HornyBar()
		dotsActions = _current_slot.CharaUI.getactionpoints()
		buff_bar    = _current_slot.CharaUI.get_buff_bar()
	if not characterData:
		return
	if LustProgressBar == null:
		LustProgressBar = _current_slot.CharaUI.getLustbar()
	if hp_Jauge:
		hp_Jauge.max_value = characterData.max_stamina
		hp_Jauge.value     = characterData.current_stamina
	if hornyJauge:
		hornyJauge.self_modulate.a  = (characterData.current_horniness * 2.0) / characterData.max_horniness
		LustProgressBar.max_value   = characterData.max_horniness
		LustProgressBar.value       = characterData.current_horniness
	if hornyParticules and characterData.current_horniness >= 50.0:
		hornyParticules.setParticulesAlpha(characterData.current_horniness / 100.0)
	elif hornyParticules:
		hornyParticules.setParticulesAlpha(0.0)
	_sync_frenzy()
	for i in range(skills.size()):
		if i < dotsActions.size():
			var dot   = dotsActions[i]
			var skill = skills[i]
			if skill.current_cooldown == 0:
				dot.modulate = Color(0.642, 0.561, 0.365)
				dot.size     = Vector2(0.1, 0.1)
			else:
				dot.modulate = Color(0.1, 0.1, 0.1)
				dot.size     = Vector2(0.5, 0.5)
	if characterData.stun && !surprise:
		if StunParticule == null:
			StunParticule = stunPart.instantiate()
			add_child(StunParticule)
			StunParticule.position.y = characterData.headPosition.y + foot_shift
	else:
		if StunParticule != null:
			StunParticule.remove()
			StunParticule = null


# ═══════════════════════════════════════════════════════════
#  COMPÉTENCES / TOUR
# ═══════════════════════════════════════════════════════════

func get_skill(index: int) -> Skill:
	if index >= 0 and index < skills.size():
		return skills[index]
	push_error("Skill index %d out of bounds for character %s" % [index, characterData.Charaname])
	return null


func is_dead() -> bool:
	return dead


func can_act() -> bool:
	return not is_dead() and characterData \
		and characterData.current_stress    < 100 \
		and characterData.current_horniness < 100


func reduce_cooldowns() -> void:
	for skill in skill_pool.values():
		# Le tour où la capacité a servi ne compte pas dans sa recharge.
		if skill.current_cooldown > 0 and skill.used_turn != turncount:
			skill.current_cooldown -= 1


## Un personnage à 0 de stamina se relève seul s'il passe TIRED_TURNS tours
## d'affilée au sol sans subir de dégâts : il regagne TIRED_RECOVERY.
const TIRED_TURNS := 2
const TIRED_RECOVERY := 2
## Tours passés au sol ; remis à 0 par tout dégât de stamina (take_damage).
var tired_turns := 0


func start_turn():
	turncount += 1
	if not characterData:
		return
	tired_turns = tired_turns + 1 if is_tired() else 0
	if characterData.stun or characterData.current_horniness >= 100 or characterData.grab:
		stunned=true
		print( characterData.Charaname + " is stunned now !")
	
	(sprite.material as ShaderMaterial).set_shader_parameter("enabled", true)
	print(characterData.Charaname + " start turn")
	sprite.self_modulate = Color(2.5, 2.5, 2.5, 1.0)
	var dmg      = 0
	var dmgHorny = 0
	for buff in buffs:
		if buff.name == "poison":
			dmg += buff.amount
		if buff.name == "poisonHorny":
			dmgHorny += buff.amount
	# Les deux poisons agissent, même portés en même temps. Le premier n'est
	# pas attendu : next_turn() teste stamina et lust juste après cet appel,
	# les deux jauges doivent donc bouger tout de suite.
	if dmg > 0 and dmgHorny > 0:
		take_damage(self, DamageEffect.Stat.HORNY, dmgHorny, false)
		await take_damage(self, DamageEffect.Stat.STAMINA, dmg, false)
	elif dmg > 0:
		await take_damage(self, DamageEffect.Stat.STAMINA, dmg, false)
	elif dmgHorny > 0:
		await take_damage(self, DamageEffect.Stat.HORNY, dmgHorny, false)
	else:
		await animate_start_Turn()
	update_stats()
	combat_manager.ui.update_ui_for_current_character(self)


func end_turn():
	CharaColor = Color(1.0, 1.0, 1.0, 1.0)
	(sprite.material as ShaderMaterial).set_shader_parameter("enabled", false)
	update_buffs()
	# Provocation subie : elle s'use à chaque tour du provoqué.
	process_taunt()
	_recover_from_tired()
	resetVisuel()
	reduce_cooldowns()
	combat_manager.ui.update_ui_for_current_character(self)
	stunned = false
	surprise = false
	# L'interposition ne tient que quelques tours. Le compteur vit sur le
	# protecteur : c'est lui qui joue à coup sûr, même si le protégé est
	# étourdi, capturé ou trop excité pour agir.
	if protect_turns > 0:
		protect_turns -= 1
		if protect_turns <= 0:
			protecting = null


## Fin du dernier tour au sol : il se relève et jouera à son prochain tour.
func _recover_from_tired() -> void:
	if dead or not is_tired() or tired_turns < TIRED_TURNS:
		return
	tired_turns = 0
	characterData.current_stamina = mini(TIRED_RECOVERY, characterData.max_stamina)
	animate_heal(TIRED_RECOVERY, self)
	update_ui()
	combat_manager.ui.log(characterData.Charaname + " gets back up")


func play_ai_turn(heroes: Array, enemies: Array):
	if not characterData or characterData.ai_brain == null:
		push_error("Aucun AiBrain assigné à %s" % name)
		return

	# Action imposée par le tutoriel, sinon le cerveau de l'IA.
	var decision: Dictionary = {}
	if combat_manager != null:
		decision = combat_manager.forced_ai_decision(self)
	if decision.is_empty():
		decision = characterData.ai_brain.decide_action(self, heroes, enemies)
		# Ne rien faire ou se déplacer : seulement s'il ne peut pas attaquer.
		if not AiBrain.has_target(decision) or decision["skill"].name == "move":
			var attack: Dictionary = characterData.ai_brain.attack_anyway(self)
			if not attack.is_empty():
				decision = attack
			elif not AiBrain.has_target(decision):
				decision = {}
	if decision.is_empty():
		print("no decision")
		resetVisuel()
		return

	current_skill = decision["skill"]
	
	combat_manager.ui.log(characterData.Charaname + " uses " + current_skill.descriptionName)

	var targetPositions: Array[PositionSlot] = []
	for t in decision.get("target", []):
		if t is PositionSlot:
			targetPositions.append(t)

	combat_manager.pending_skill = current_skill
	current_skill.owner          = self
	await get_tree().create_timer(0.5).timeout

	# ── 1. Animation d'abord ─────────────────────────────────
	var target_chars: Array[Character] = []
	for slot: PositionSlot in targetPositions:
		if slot.occupant != null:
			target_chars.append(slot.occupant)

	if not target_chars.is_empty() and current_skill.name != "move":
		await animate_attack(target_chars, current_skill)

	# ── 2. Effets après ──────────────────────────────────────
	for thetarget in targetPositions:
		targetPositions[0] = await current_skill.use(thetarget)

	# Recharge comme pour les héros (le coût en stamina reste réservé à eux).
	current_skill.start_cooldown()

	await combat_manager.flush_startSkills_affinity_reaction()

	for slot in targetPositions:
		if slot.occupant:
			slot.occupant.update_ui()
	# Les échelles de buffs baissent une seule fois, dans end_turn().
	update_stats()
	resetVisuel()


# ═══════════════════════════════════════════════════════════
#  CIBLAGE
# ═══════════════════════════════════════════════════════════

func set_targetable(state: bool):
	is_targetable  = state
	arrow.visible  = state
	if state:
		sprite.modulate      = Color(1, 1, 1)
		sprite.self_modulate = Color(2.5, 2.5, 2.5, 1.0)
	else:
		sprite.modulate      = Color(0.5, 0.5, 0.5)
		sprite.self_modulate = Color(1.0, 1.0, 1.0, 1.0)


func _input_event(_viewport, event, _shape_idx):
	if is_targetable and event is InputEventMouseButton and event.pressed:
		emit_signal("target_selected", self)


func select_as_target():
	print("Cible sélectionnée : ", self.name)
	combat_manager.select_target(self)
	arrow.visible = false


# ═══════════════════════════════════════════════════════════
#  AFFECTATION / MORT
# ═══════════════════════════════════════════════════════════

func surprised():
	if characterData:
		characterData.stun = true
		surprise = true
	exclamation = TextureRect.new()
	exclamation.texture             = preload("res://UI/exclamation.png")
	exclamation.stretch_mode        = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	exclamation.custom_minimum_size = Vector2(32, 32)
	exclamation.position            = Vector2(0, -164 + foot_shift)
	add_child(exclamation)


func isdead():
	dead = true
	print(characterData.Charaname + " is dead")


## Vrai tant que l'écran d'extase a été montré et que la lust est restée
## au max : il ne se rejoue qu'après être redescendu sous le max.
var _ecstasy_shown := false

## Écran « <Nom> lost control » quand un héros atteint sa lust max.
func check_ecstasy() -> void:
	if characterData == null or not characterData.is_player_controlled or dead:
		return
	if characterData.current_horniness < characterData.max_horniness:
		_ecstasy_shown = false
		return
	if _ecstasy_shown:
		return
	_ecstasy_shown = true
	await EcstasyOverlay.play(characterData, get_tree())


func take_damage(source: Character, stat: int, amount: int, typeMagic: bool, skillused: Skill = null) -> void:
	var damage := 0
	for buff in buffs:
		if buff.name == "Target":
			combat_manager.pending_skill.reducecost = buff.amount
	_show_hit_texture()

	match stat:
		DamageEffect.Stat.STAMINA:
			tired_turns = 0
			for tag in characterData.tags:
				if tag == "maso":
					var littlebuff := load("res://characters/kink/littleattackbuff.tres")
					add_buff(littlebuff)
					characterData.current_horniness = max(0, characterData.current_horniness + 2)
			if source != self:
				for tag in source.characterData.tags:
					if tag == "sadist":
						source.characterData.current_horniness = max(0, source.characterData.current_horniness + 2)
					if tag == "degrader":
						source.characterData.current_horniness = max(0, source.characterData.current_horniness + floor(characterData.current_stress / 2))
				damage = max(0, (amount + source.characterData.attack) - characterData.defense)
				print(self.name + " take " + str(damage) + " damage from " + source.name)
			else:
				damage = amount
			for eq in characterData.equipped_items:
				eq.on_receive_attack(self, source, damage)
			if characterData.current_stamina > 0:
				characterData.current_stamina = clamp(characterData.current_stamina - damage, 0, characterData.max_stamina)
				if characterData.current_stamina == 0 and characterData.isOneshot:
					isdead()
			else:
				if characterData.IsDemon and typeMagic:
					combat_manager.nb_crystaleloot += 1
				isdead()
			if dead:
				animate_bonk()
			else:
				await animate_take_damage(damage, source)

		DamageEffect.Stat.HORNY:
			damage = amount
			if source == self:
				characterData.current_horniness = max(0, characterData.current_horniness + damage)
			else:
				damage = max(0, amount - characterData.willpower)
				characterData.current_horniness = max(0, characterData.current_horniness + damage)
			for eq in characterData.equipped_items:
				eq.on_receive_attack(self, source, damage)
			await animate_get_horny(damage, source)
			update_ui()

		DamageEffect.Stat.STRESS:
			for tag in characterData.tags:
				if tag == "exib":
					amount -= 2
					await take_damage(self, DamageEffect.Stat.STAMINA, 2, false)
					characterData.attack -= exibBonusAtt
					exibBonusAtt          = floor(characterData.current_stress / 10)
					characterData.attack += exibBonusAtt
				if tag == "depraved":
					var usedSkills: Array[Skill] = []
					for skill in skills:
						if skill.current_cooldown > 0:
							usedSkills.append(skill)
					if not usedSkills.is_empty():
						usedSkills.pick_random().current_cooldown -= 1
					characterData.current_horniness = max(0, characterData.current_horniness + 2)
			damage = max(0, amount - characterData.willpower)
			characterData.current_stress = max(0, characterData.current_stress + damage)

	shake_camera(20.0)
	update_ui()
	# Lust max atteinte (par ce coup, ou pour l'attaquant sadist/degrader).
	await check_ecstasy()
	if source != null and source != self and is_instance_valid(source):
		await source.check_ecstasy()

	# Certains ennemis réagissent au fait d'encaisser : la pile de Slimes
	# recrache le héros qu'elle a avalé une fois passée sous 50 % de PV.
	# Le comportement vit dans le cerveau d'IA, pas ici.
	if characterData != null and characterData.ai_brain != null \
			and characterData.ai_brain.has_method("on_damage_taken"):
		characterData.ai_brain.on_damage_taken(self)


# ═══════════════════════════════════════════════════════════
#  AFFINITÉS
# ═══════════════════════════════════════════════════════════

func play_affinity_reaction(bark_text: String) -> void:
	emit_signal("skill_animation_started")
	await animate_start_Turn()
	await show_bark(bark_text)
	emit_signal("skill_animation_finished")


## `wait` = temps rendu à l'appelant ; la bulle, elle, reste affichée sa
## durée complète (Bark.display_time) même si l'appelant reprend avant.
## `wait` < 0 : attendre que la bulle ait complètement disparu.
## `display_time` > 0 : durée de lecture de cette bulle (sinon celle de la scène).
func show_bark(text: String, wait: float = 2.0, display_time: float = -1.0):
	if not characterData or characterData.bark_scene == null:
		return
	if current_bark and is_instance_valid(current_bark):
		current_bark.queue_free()
	current_bark = characterData.bark_scene.instantiate()
	if display_time > 0.0:
		current_bark.display_time = display_time
	add_child(current_bark)
	current_bark.set_text(text, characterData.Charaname, head_center())
	if wait < 0.0:
		await current_bark.tree_exited
		return
	await get_tree().create_timer(wait).timeout
func show_outline():
	(sprite.material as ShaderMaterial).set_shader_parameter("enabled", true)

func hide_outline():
	(sprite.material as ShaderMaterial).set_shader_parameter("enabled", false)

func slur():
	if characterData:
		show_bark(characterData.taunts.pick_random())


func add_affinity(target: Character, amount: int):
	var key := target.characterData.Charaname
	if characterData.affinity.has(key):
		characterData.change_affinity(key, amount)


func reduce_affinity(target: Character, amount: int):
	add_affinity(target, -amount)


func get_affinity(target: Character) -> int:
	var key := target.characterData.Charaname
	if characterData.affinity.has(key):
		return characterData.affinity[key]
	return 0


# ═══════════════════════════════════════════════════════════
#  VISUEL / RESET
# ═══════════════════════════════════════════════════════════

## Fatigué = stamina à 0 : le personnage reste affalé sur son sprite
## « dead portrait », même quand on le frappe.
func is_tired() -> bool:
	return characterData != null and characterData.current_stamina <= 0


## Seul endroit qui affiche la pose fatiguée. Un personnage qui tombe à 0 de
## stamina pendant une attaque ne s'affale qu'une fois revenu à sa place :
## en attendant il garde sa pose, et after_skilluse / assign_character
## rappellent cette fonction à l'arrivée. S'il était déjà affalé, il le reste.
func show_tired_pose() -> void:
	if not is_tired() or characterData.dead_portrait_texture == null:
		return
	var slumped := sprite.texture == characterData.dead_portrait_texture
	if not slumped and (getattacked or attacking or travels > 0):
		return
	sprite.texture = characterData.dead_portrait_texture
	# ── Cas spécial : persos à 2 sprites (ex. MommyBoss) ──
	# pivotcorps n'a pas de texture "morte" → on le masque pour
	# ne pas avoir le corps vivant sous une tête morte.
	var corpse_pivot := get_node_or_null("pivotcorps") as Node2D
	if corpse_pivot:
		corpse_pivot.visible = false


## Sprite « touché », sauf pour un personnage fatigué qui garde son sprite
## « dead portrait » pendant qu'on le frappe.
func _show_hit_texture() -> void:
	if is_tired():
		show_tired_pose()
		return
	show_hit_pose()


## Durée de la pose « touché ».
const HIT_POSE_TIME := 0.5
var _hit_pose_token := 0

## Pose « touché » pendant HIT_POSE_TIME, puis retour à la pose normale
## (portrait, pose de kink à lust max, ou portrait K.O.). Un nouveau coup
## pendant ce temps relance le compteur.
func show_hit_pose() -> void:
	if characterData == null or characterData.current_stamina <= 0:
		return
	if characterData.Hit_texture != null:
		sprite.texture = characterData.Hit_texture
	_hit_pose_token += 1
	var token := _hit_pose_token
	await get_tree().create_timer(HIT_POSE_TIME).timeout
	if not is_instance_valid(self) or token != _hit_pose_token:
		return
	# Encore devant, pris dans l'animation d'attaque (charme de la nymphe…) :
	# la pose reste jusqu'au retour à la place (after_skilluse la rend).
	if getattacked:
		return
	if characterData.Hit_texture != null and sprite.texture != characterData.Hit_texture:
		return  # une autre pose a déjà pris la place (attaque, etc.)
	_restore_pose()


func _restore_pose() -> void:
	if is_tired():
		show_tired_pose()
		return
	sprite.texture = characterData.portrait_texture
	if characterData.current_horniness >= characterData.max_horniness and lust_pose_texture != null:
		sprite.texture = lust_pose_texture


func resetVisuel():
	sprite.modulate = CharaColor
	if _current_slot and not attacking and not getattacked:
		self.z_index         = _current_slot.z_index
		self.global_position = _current_slot.global_position
		self.scale           = CharaScale
 
	if characterData and characterData.current_stamina > 0 and not attacking and not getattacked:
		sprite.texture = characterData.portrait_texture
		# Pose de kink à lust max (nu, masturbation) tant que la lust y reste.
		if characterData.current_horniness < characterData.max_horniness:
			lust_pose_texture = null
		elif lust_pose_texture != null:
			sprite.texture = lust_pose_texture
 
	show_tired_pose()
 
	if characterData.current_stamina > 0:
		modulate = Color(1.0, 1.0, 1.0)
		# Si le perso revient à la vie (heal, nouveau combat…), on
		# remontre pivotcorps. Sans ça il resterait masqué pour
		# toujours.
		var corpse_pivot := get_node_or_null("pivotcorps") as Node2D
		if corpse_pivot and not corpse_pivot.visible:
			corpse_pivot.visible = true
 
	update_ui()


func shake_camera(strength := 5.0):
	if cam and cam.has_method("shake"):
		cam.shake(strength)


# ═══════════════════════════════════════════════════════════
#  ANIMATIONS
# ═══════════════════════════════════════════════════════════

func animate_start_Turn():
	emit_signal("skill_animation_started")
	var tween      := create_tween() as Tween
	CharaScale      = _current_slot.position_data.chara_scale() if _current_slot else CharaScale
	var norm_size   = CharaScale
	var big_size    = Vector2(norm_size.x * 1.1, norm_size.y * 1.3)
	tween.tween_property(self, "scale", big_size,  0.2).set_delay(0.2)
	tween.tween_property(self, "scale", norm_size, 0.2)
	await tween.finished
	emit_signal("skill_animation_finished")


func animate_get_horny(damage: int, source: Character = null):
	emit_signal("skill_animation_started")
	_show_hit_texture()
	var effect_instance  = HornyEffectScene.instantiate()
	get_tree().current_scene.add_child(effect_instance)
	effect_instance.global_position = global_position + Vector2(0, -30)
	if effect_instance.has_method("setup"):
		effect_instance.setup(damage)
	if source == self:
		var tween    := create_tween() as Tween
		var norm_size = CharaScale
		var big_size  = Vector2(norm_size.x * 1.1, norm_size.y * 1.3)
		tween.tween_property(self, "scale", big_size,  0.2)
		tween.tween_property(self, "scale", norm_size, 0.2)
		await tween.finished
		if not is_tired():
			sprite.texture = characterData.portrait_texture
	emit_signal("skill_animation_finished")


func animate_take_damage(damage: int, source: Character, _usedSkill: Skill = null):
	emit_signal("skill_animation_started")
	await get_tree().create_timer(0.2).timeout
	show_hit_pose()
	var effect_instance = DamageEffectScene.instantiate()
	get_tree().current_scene.add_child(effect_instance)
	effect_instance.global_position = global_position + Vector2(50, -140)
	if effect_instance.has_method("setup"):
		effect_instance.setup(damage, Color(1, 0.4, 0.3))
	await get_tree().create_timer(0.5).timeout
	if source == self and characterData.current_stamina > 0:
		sprite.texture = characterData.portrait_texture
	emit_signal("skill_animation_finished")


func animate_heal(damage: int, _source: Character, color = null):
	emit_signal("skill_animation_started")
	var delay = 0.5
	await get_tree().create_timer(0.2).timeout
	if _source.characterData.Charaname == "Mystic":
		delay = 1.0
	var effect_instance = healEffectScene.instantiate()
	get_tree().current_scene.add_child(effect_instance)
	effect_instance.global_position = global_position + Vector2(100, -240)
	if effect_instance.has_method("setup"):
		effect_instance.setup(damage, color)
	emit_signal("skill_animation_finished")


func DebuffAnim(text):
	emit_signal("skill_animation_started")
	var effect_instance = DebuffEffectScene.instantiate()
	get_tree().current_scene.add_child(effect_instance)
	effect_instance.global_position = global_position + Vector2(0, -210)
	if effect_instance.has_method("setup"):
		effect_instance.setup(text)
	emit_signal("skill_animation_finished")


func miss_animation(_target: Character):
	emit_signal("skill_animation_started")
	var miss_instance = MissEffectScene.instantiate()
	get_tree().current_scene.add_child(miss_instance)
	miss_instance.global_position = global_position + Vector2(0, -140)
	if miss_instance.has_method("setup"):
		miss_instance.setup()
	var start_pose = position
	var esquiv_pose = start_pose + Vector2(-100, 0)
	var tween := create_tween() as Tween
	tween.tween_property(self, "position", esquiv_pose, 0.0)
	tween.tween_property(self, "position", start_pose,  0.2).set_delay(0.2)
	await tween.finished
	emit_signal("skill_animation_finished")


func animate_bonk():
	emit_signal("skill_animation_started")
	if not characterData.IsDemon:
		var effect_instance = BonkEffectScene.instantiate()
		get_tree().current_scene.add_child(effect_instance)
		effect_instance.global_position = global_position + Vector2(0, -30)
		if effect_instance.has_method("setup"):
			effect_instance.setup(0)
	emit_signal("skill_animation_finished")


# ═══════════════════════════════════════════════════════════
#  ANIMATE_ATTACK  (skill + cibles multiples)
# ═══════════════════════════════════════════════════════════

## Retourne la position globale du marqueur anatomique demandé
func _get_effect_anchor_pos(anchor: int) -> Vector2:
	var offset: Vector2
	if anchor == Skill.EffectAnchor.HEAD:
		offset = characterData.headPosition
	elif anchor == Skill.EffectAnchor.TORSO:
		offset = characterData.torso_Position
	else:
		offset = Vector2.ZERO
	return global_position + (offset + Vector2(0, foot_shift)) * scale


## Spawn un VFX sur ce personnage à l'ancrage demandé
func _spawn_vfx(scene: PackedScene, anchor: int) -> void:
	if scene == null:
		return
	var vfx := scene.instantiate()
	add_child(vfx)
	if !characterData.is_player_controlled :
		vfx.scale.x =-1
	if combat_manager.gm.teamCorrupted:
		vfx.scale.x =-1
	if characterData.inquisition == true:
		vfx.scale.x=1
	vfx.global_position = _get_effect_anchor_pos(anchor)


## Spawn le VFX cible sur un Character donné
func _spawn_vfx_on_target(tgt: Character) -> void:
	if current_skill.target_effect_scene == null:
		return
	if tgt in _missed_targets:
		print("tgt in _missed_targets ; don't spawn VFX target")
		return
	var vfx := current_skill.target_effect_scene.instantiate()
	tgt.add_child(vfx)
	if tgt.characterData.is_player_controlled and !combat_manager.gm.teamCorrupted:
		vfx.scale.x =-1
	if tgt.characterData.inquisition:
		vfx.scale.x =-1
	vfx.global_position = tgt._get_effect_anchor_pos(current_skill.target_effect_anchor)


## Vrai si la skill cible des alliés
func _skill_targets_ally() -> bool:
	var t := current_skill.the_target_type
	return t in [
		Skill.target_type.ALLY,
		Skill.target_type.FRONT_ALLY,
		Skill.target_type.BACK_ALLY,
		Skill.target_type.ALL_ALLY,
	]


# ──────────────────────────────────────────────────────────
#  animate_attack
#  targets : Array[Character]
#  skill   : Skill  (gère textures, VFX, durée)
# ──────────────────────────────────────────────────────────

func animate_attack(targets: Array, skill: Skill) -> void:
	
	(sprite.material as ShaderMaterial).set_shader_parameter("enabled", false)
	if targets.is_empty():
		emit_signal("skill_animation_finished")
		return

	current_skill  = skill
	var multi      := targets.size() > 1
	var target     : Character = targets[0]
	var cm         := combat_manager

	emit_signal("skill_animation_started")
	attacking        = true
	if buff_bar: buff_bar.visible = false

	# ── Positions de scène (Node2D dans la scène de combat) ──
	var hero_P   : Vector2 = cm.hero_skillP.global_position
	var hero_P2  : Vector2 = cm.hero_skillP2.global_position
	var hero_P3  : Vector2 = cm.hero_skillP3.global_position
	var enemy_P  : Vector2 = cm.enemy_skillP.global_position
	var enemy_P2 : Vector2 = cm.enemy_skillP2.global_position
	var enemy_P3 : Vector2 = cm.enemy_skillP3.global_position #position help allie

	# ── Position du caster ───────────────────────────────────
	# Contact → P (proche de la cible) | Distance → P3 (position arrière)
	var caster_dest : Vector2
	if current_skill.is_contact:
		caster_dest = hero_P if characterData.is_player_controlled else enemy_P
	else:
		caster_dest = hero_P3 if characterData.is_player_controlled else enemy_P3
	normal_size = scale
	var big_size : Vector2 = normal_size * 2.0

	# ── Position cible (cible unique seulement) ──────────────
	var ally_skill := _skill_targets_ally()
	var target_dests : Dictionary = {}   # Character → Vector2

	if not multi:
		for tgt: Character in targets:
			if tgt.buff_bar: tgt.buff_bar.visible = false
			tgt.getattacked      = true
			var dest: Vector2
			# Les cibles vont toujours en P2, qu'elles soient alliées ou ennemies
			if tgt.characterData.is_player_controlled:
				dest = hero_P2
			else:
				dest = enemy_P2
			target_dests[tgt] = dest
	else:
		for tgt: Character in targets:
			if tgt.buff_bar: tgt.buff_bar.visible = false
			tgt.getattacked      = true
			

	# ── Textures ─────────────────────────────────────────────
	sprite.texture = current_skill.ImageSkill
	var has_heal := current_skill.effects.any(func(e): return e is HealEffect)
	var show_hit  := not has_heal and not current_skill.is_beneficial
	if show_hit:
		for tgt: Character in targets:
			if tgt != self and tgt.characterData.current_stamina > 0:
				tgt.show_hit_pose()

	# ── VFX caster ───────────────────────────────────────────
	_spawn_vfx(current_skill.caster_effect_scene, current_skill.caster_effect_anchor)
	# Son de la compétence, au début de l'attaque (héros comme ennemis).
	cm._play_skill_sound(current_skill)

	# ── Mise en place ─────────────────────────────────────────
	z_index         = 20
	self.modulate.a = 0.0

	# Contact  → téléport hors écran puis tween vers P
	# Distance → téléport sur P (hors écran) puis tween vers P3
	if current_skill.is_contact:
		if characterData.is_player_controlled:
			position = Vector2(hero_P.x, caster_dest.y)
		else:
			position = Vector2(enemy_P.x, caster_dest.y)
	else:
		# P est hors écran, on y téléporte sans transition
		var offscreen : Vector2 = hero_P if characterData.is_player_controlled else enemy_P
		position = offscreen

	var cam_zoom_big := Vector2(cam.baseZoom * 1.1)
	const T_SETUP    := 0.15

	var tween := create_tween()
	tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(self,            "position",   caster_dest,   T_SETUP)
	tween.parallel().tween_property(self,            "scale",      big_size,      0.0)
	tween.parallel().tween_property(self,            "modulate:a", 1.0,           T_SETUP)
	tween.parallel().tween_property(ShadowBackground,"modulate:a", 1.0,           T_SETUP)
	tween.parallel().tween_property(cam,             "zoom",       cam_zoom_big,  T_SETUP)

	# Déplace la caméra vers la zone de confrontation
	var cam_target_pos = cam.position
	if not target.characterData.is_player_controlled:
		cam_target_pos.x += 90
	else:
		cam_target_pos.x -= 90
	if current_skill.is_contact:
		tween.parallel().tween_property(cam, "position", cam_target_pos, T_SETUP)

	for tgt: Character in targets:
		tgt.modulate.a = 0.0
		if not multi:
			tgt.z_index = 20
		
		
		if target_dests.has(tgt):
			if tgt.characterData.Charaname=="Spitter":
				target_dests[tgt].y-=60
			tween.parallel().tween_property(tgt, "position",   target_dests[tgt], T_SETUP)
			tween.parallel().tween_property(tgt, "scale",      big_size,          T_SETUP)
		tween.parallel().tween_property(tgt, "modulate:a", 1.0, T_SETUP)

	# ── Animation d'attaque ───────────────────────────────────
	tween.tween_interval(0.1)

	if current_skill.is_contact:
		# Avance au contact
		var contact_dest : Vector2
		if not multi:
			var td  : Vector2 = target_dests.get(target, target.position)
			var dir := (td - caster_dest).normalized()
			contact_dest = td + dir * -current_skill.distance_contact * CharaSize.FACTOR
		else:
			var mid := Vector2.ZERO
			for tgt: Character in targets:
				mid += tgt.position
				if tgt.characterData.Charaname=="Spitter":
					mid.y+=60
			mid /= targets.size()
			var dir := (mid - caster_dest).normalized()
			contact_dest = mid + dir * -current_skill.distance_contact * CharaSize.FACTOR
			
		tween.tween_property(self, "position", contact_dest, 0.18)
	else:
		# Aller-retour sur place
		var nudge := caster_dest + (Vector2(60, 0) if characterData.is_player_controlled else Vector2(-60, 0))
		tween.tween_property(self, "position", nudge,        0.12)
		tween.tween_property(self, "position", caster_dest,  0.10)

	# ── Impact ───────────────────────────────────────────────
	tween.tween_callback(_on_attack.bind(targets))
	await tween.finished


func _on_attack(targets: Array) -> void:
	# VFX sur chaque cible
	for tgt: Character in targets:
		_spawn_vfx_on_target(tgt)
	
	# Pause pendant la durée définie par la skill
	await get_tree().create_timer(current_skill.duration).timeout
	
	# ── Retour aux positions d'origine ───────────────────────
	# Si skip_target_return_anim est activé (ex: MoveToPosition gère le déplacement),
	# on ne tweene pas le retour des personnages — seulement caméra et shadow.
	const T_BACK := 0.25
	var ret := create_tween()
	ret.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)

	# Le caster revient toujours à son slot
	ret.parallel().tween_property(self, "position", _current_slot.global_position,     T_BACK)
	ret.parallel().tween_property(self, "scale",    _current_slot.position_data.chara_scale(), T_BACK)

	# Les targets : scale remise mais position gérée par MoveToPosition si skip activé
	for tgt: Character in targets:
		if tgt._current_slot:
			ret.parallel().tween_property(tgt, "scale", tgt._current_slot.position_data.chara_scale(), T_BACK)
			if not current_skill.skip_target_return_anim:
				ret.parallel().tween_property(tgt, "position", tgt._current_slot.global_position, T_BACK)

	# Caméra et shadow reviennent toujours
	ret.parallel().tween_property(ShadowBackground, "modulate:a", 0.0,             T_BACK)
	ret.parallel().tween_property(cam,              "zoom",       cam.baseZoom,     T_BACK)
	ret.parallel().tween_property(cam,              "position",   Vector2(960, 540), T_BACK)

	await ret.finished
	if current_skill.skip_target_return_anim:
		await _bring_back_unmoved(targets, T_BACK)
	after_skilluse(targets)


## La compétence devait déplacer ses cibles, mais le déplacement n'a pas eu
## lieu (cible ou occupant inamovible…) : elles reviennent à leur place au
## lieu de rester devant jusqu'au tour suivant.
func _bring_back_unmoved(targets: Array, time: float) -> void:
	var back: Tween = null
	for tgt in targets:
		if not is_instance_valid(tgt) or tgt._current_slot == null or tgt.travels > 0:
			continue
		if tgt.global_position.distance_to(tgt._current_slot.global_position) < 2.0:
			continue
		if back == null:
			back = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
		back.tween_property(tgt, "global_position", tgt._current_slot.global_position, time)
	if back != null:
		await back.finished


func after_skilluse(targets: Array) -> void:
	attacking        = false
	if buff_bar: buff_bar.visible = true
	sprite.self_modulate = Color(1.0, 1.0, 1.0, 1.0)

	# Reset caster (tombé à 0 de stamina pendant son attaque : il s'affale ici)
	sprite.texture = characterData.portrait_texture
	if not targets.has(self):
		show_tired_pose()
	if _current_slot:
		z_index = _current_slot.z_index
		# scale déjà remis par le tween dans _on_attack

	# Callbacks équipements (on passe la première cible pour compatibilité)
	for tag in characterData.tags:
		if tag == "degrader":
			slur()
	var first_target : Character = targets[0] if not targets.is_empty() else self
	for eq in characterData.equipped_items:
		eq.after_skill_use(self, current_skill, first_target)

	# Reset cibles
	for tgt: Character in targets:
		tgt.getattacked      = false
		if tgt.buff_bar: tgt.buff_bar.visible = true
		if tgt._current_slot:
			tgt.z_index = tgt._current_slot.z_index
			tgt.scale   = tgt._current_slot.position_data.chara_scale()
		# Retour à la pose normale seulement maintenant, la cible revenue à
		# sa place (pose de lust max ou K.O. comprises).
		if tgt != self:
			tgt._restore_pose()
		else:
			show_tired_pose()

	emit_signal("skill_animation_finished")

func Higlight():
	sprite.self_modulate= Color(2.5,2.5,2.5,1.0)
func resetHighlight():
	sprite.self_modulate= Color(1.0,1.0,1.0,1.0)
