extends Resource
class_name CampSkill

@export var name: String = "Dialogue"
@export var description: String = "engage une discution"
@export var icon: Texture2D
@export var cost: int = 1   # coût en points de camp / ressources
@export var standarEnd: bool = true
enum TargetType {
	SELF,
	ALLY,
	ALL_ALLIES
}
@export_enum("Self", "Ally", "All Allies")
var target_type: int = TargetType.SELF
var used:bool =false
@export var effects: Array[CampEffect] = []   # une liste d’effets appliqués

## Infobulle au survol, même mise en forme que Skill.tooltip_bbcode().
func tooltip_bbcode(name_size := 24) -> String:
	var out := "[font_size=%d][color=#f2d38a]%s[/color][/font_size]" % [name_size, name]
	if description != "":
		out += "\n" + description
	return "[center]%s[/center]" % out


## Compétences que tout le monde a (Masturbate, Dialogue, Flirt) : seule une
## compétence propre au personnage s'affiche dans le menu personnage.
const COMMON := ["Masturbate", "Dialogue", "Flirt"]

func is_common() -> bool:
	return COMMON.has(name)


func use(user: CharaCamp, targets: Array[CharaCamp]):
	# Première capacité utilisée : le campement de la salle est consommé.
	user.camp.mark_camp_used()
	for effect in effects:
		for target in targets:
			effect.apply(user, target)
	if standarEnd:
		user.camp.After_camp_skill(user.camp.skillused)
