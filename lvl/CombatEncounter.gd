extends Resource
class_name CombatEncounter

@export var enemy_scenes: Array[PackedScene] = []
## Slot de chaque ennemi (index dans les positions ennemies : 0-1 avant,
## 2-3 arrière). Vide = dans l'ordre (0, 1, 2…). Permet de laisser un trou,
## par ex. un ennemi devant et un en arrière.
@export var enemy_slots: Array[int] = []
@export var loots: Array[Equipment] = []  
@export var description: String = ""
@export var imageEmbuscade: Texture2D

@export_group("Difficulté")
## Multiplie la stamina des ennemis de cette rencontre (1 = leur fiche).
## Monte doucement d'une salle à l'autre du donjon.
@export_range(0.5, 2.0, 0.05) var enemy_stamina_scale: float = 1.0
## Ajouté à l'attaque de chaque ennemi de cette rencontre (peut être négatif).
@export var enemy_attack_bonus: int = 0

@export_group("Réplique d'ouverture")
## Charaname de l'ennemi qui parle au début du combat (vide = personne).
@export var opening_bark_speaker: String = ""
## Ce qu'il dit, dans une bulle, avant le premier tour.
@export_multiline var opening_bark_text: String = ""

@export_group("Cartes d'affinité")
## Chance de gagner une carte à la victoire. < 0 = celle du GameManager.
@export_range(-1.0, 1.0) var card_drop_chance: float = -1.0
## Cartes que ce combat peut donner. Vide = la réserve du GameManager.
@export var card_pool: Array[AffinityCard] = []
@export_group("")
