extends Resource
class_name ExplorationSkill

# --- Identité
@export var name: String = "Confession"
@export var descriptionName: String = "Confession"
@export var description: String = "Convertit du Lust en Guilt sur un allié."
@export var icon: Texture2D
@export var animTexture : Texture
# --- Ciblage
enum TargetType { SELF, ALLY, ANY }
@export var target_type: TargetType = TargetType.ANY

# --- Effet : conversion lust → guilt
## Combien de Lust le lanceur perd
@export var lust_cost: int = 20
## Combien de Guilt la cible gagne
@export var guilt_gain: int = 15
## Si vrai : applique aussi le guilt au lanceur (utile en SELF)
@export var apply_guilt_to_caster_too: bool = false
## Stamina perdue par la cible (le fouet fait mal, même hors combat). Ne la
## met jamais à 0 : on ne met pas un allié hors de combat en exploration.
@export var target_stamina_cost: int = 0

# --- VFX (optionnels, comme les skills de combat)
## VFX joué sur le LANCEUR
@export var caster_effect_scene: PackedScene
## VFX joué sur la CIBLE
@export var target_effect_scene: PackedScene

# --- Cooldown (optionnel)
@export var cooldown: int = 0
var current_cooldown: int = 0


func can_use(caster_data: CharacterData) -> bool:
	if caster_data == null:
		return false
	if current_cooldown > 0:
		return false
	
	return true


## Une seule fois par personnage et par passage dans une salle. Porte guettée,
## camp ou sauvegarde rechargée dans la même salle ne redonnent pas de coup.
func can_target(target_data: CharacterData, room_id: String) -> bool:
	return target_data != null and target_data.explo_skill_room != room_id


## Applique l'effet du skill. NE gère PAS les animations (c'est fait dans ExplorationManager).
func apply_effect(caster: Node, target: Node) -> void:
	var caster_data: CharacterData = caster.characterData
	var target_data: CharacterData = target.characterData

	print ("Whip !")

	target_data.current_horniness = max (target_data.current_horniness-lust_cost,0)
	target_data.current_stamina -= stamina_cost_for(target_data)

	# La cible gagne du Guilt (au max sa marge restante)
	var actual_guilt_gain: int = min(guilt_gain, target_data.max_stress - target_data.current_stress)
	target_data.current_stress += actual_guilt_gain

	if apply_guilt_to_caster_too and caster != target:
		var caster_guilt_gain: int = min(guilt_gain, caster_data.max_stress - caster_data.current_stress)
		caster_data.current_stress += caster_guilt_gain

	current_cooldown = cooldown


## Stamina réellement retirée à la cible par apply_effect (pour l'affichage).
func stamina_cost_for(target_data: CharacterData) -> int:
	return clampi(target_stamina_cost, 0, maxi(0, target_data.current_stamina - 1))
