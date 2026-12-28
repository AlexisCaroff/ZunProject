extends CampEffect
class_name CampDialogueEffect

@export var name: String
@export_file("*.txt") var dialoguePriest: String
@export_file("*.txt") var dialogueMystic: String
@export_file("*.txt") var dialogueHunter: String
@export_file("*.txt") var dialogueWarrior: String

func apply(user: CharaCamp, target: CharaCamp):
	var camp = user.camp
	if not camp:
		return

	for chara in camp.characters:
		chara.set_targetable(false)

	var file_path := ""
	match target.characterData.Charaname:
		"Priestess": file_path = dialoguePriest
		"Mystic":    file_path = dialogueMystic
		"Hunter":    file_path = dialogueHunter
		"Warrior":   file_path = dialogueWarrior
		_:
			print("Aucun dialogue défini pour ", target.characterData.Charaname)
			return

	var dialogue_manager: DialogueManager = camp.get_node_or_null("DialogueManager")
	if not dialogue_manager or file_path == "":
		return

	user.characterData.change_mutual_affinity(target.characterData, 20)

	# load_dialogue détecte automatiquement les participants et configure le layout
	dialogue_manager.load_dialogue(file_path)
	dialogue_manager.start_dialogue()

	dialogue_manager.dialogue_finished.connect(
		func():
			# Premier dialogue validé : le flirt devient possible entre eux.
			user.characterData.mark_talked_with(target.characterData)
			camp.After_camp_skill(user.camp.skillused),
		CONNECT_ONE_SHOT
	)
