extends Resource
class_name Equipment
@export var icon: Texture2D
@export var name: String
@export var description: String
@export var isCursed: bool= false
## Effet caché d'un objet corrompu. Ni la corruption ni cet effet (ni les
## bonus négatifs) ne s'affichent avant que la Mystique ait identifié
## l'objet au camp (compétence « Assessment », GameManager.identify_all_items).
@export_multiline var curse_description: String = ""
@export var number :int =1
# --- Modificateurs de stats ---
@export var Max_stamina_bonus: int =0
@export var Max_lust_bonus: int =0
@export var Max_Guilt_bonus: int =0
@export var attack_bonus: int = 0
@export var defense_bonus: int = 0
@export var willpower_bonus: int = 0

@export var evasion_bonus: int = 0
@export var initiative_bonus: int = 0
@export var peekbonus: int = 0

# --- Cooldown ---
# Réduit le cooldown de TOUS les skills (en tours)
@export var global_cooldown_reduction: int = 0

# Réduction ciblée (par nom de skill ou tag)
@export var skill_specific_cooldown: Dictionary[String, int] = {}
# --- Effets spéciaux ---
# Appelé quand ce personnage utilise une compétence
func on_skill_use(_user: Character, _skill: Skill, _target: Character):
	pass

# Appelé quand ce personnage reçoit une attaque
func on_receive_attack(_user: Character, _attacker: Character, _damage: int):
	pass
func after_skill_use(user: Character, skill: Skill, _target: Character):
	pass


## Effets codés dans la classe de l'objet (hors bonus de stats), en clair pour
## l'infobulle. Chaque entrée : [texte, vrai si l'effet est positif].
func special_effects() -> Array:
	return []


## Clé d'identification : tous les exemplaires d'un même objet partagent
## leur identification (cf. GameManager.identified_items).
func item_key() -> String:
	return resource_path if resource_path != "" else name
