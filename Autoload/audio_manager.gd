extends Node

const SAVE_PATH := "user://audio_settings.cfg"

var tracks: Array[AudioStream] = []
var track_names: Array[String] = []
var current_track_index: int = 0
var music_enabled: bool = false
var volume_linear: float = 0.8
## Gain fixe de la musique, en plus du curseur de volume. Chaque -10 dB
## divise à peu près par deux le volume perçu : -30 dB ≈ un huitième.
const MUSIC_GAIN_DB := -30.0

@onready var _player: AudioStreamPlayer = AudioStreamPlayer.new()

func _ready() -> void:
	add_child(_player)
	# Les boutons à fond rectangulaire (menus, HUD) font un « toc » bois.
	get_tree().node_added.connect(_on_node_added)
	_player.bus = "Music"  # crée un bus "Music" dans le Project > Audio ou remplace par "Master"
	_player.finished.connect(_on_track_finished)
	_load_settings()

# ---------- API publique ----------

func register_tracks(streams: Array[AudioStream], names: Array[String]) -> void:
	tracks = streams
	track_names = names

func play(index: int = current_track_index) -> void:
	if tracks.is_empty() or not music_enabled:
		return
	current_track_index = clampi(index, 0, tracks.size() - 1)
	_player.stream = tracks[current_track_index]
	_player.volume_db = linear_to_db(volume_linear) + MUSIC_GAIN_DB
	_player.play()

func stop() -> void:
	_player.stop()

func set_enabled(enabled: bool) -> void:
	music_enabled = enabled
	if music_enabled:
		play()
	else:
		stop()
	_save_settings()

func set_volume(linear: float) -> void:
	# linear : 0.0 à 1.0 depuis le slider
	volume_linear = clampf(linear, 0.0, 1.0)
	_player.volume_db = linear_to_db(volume_linear) + MUSIC_GAIN_DB
	_save_settings()

func get_volume_linear() -> float:
	return volume_linear

func next_track() -> void:
	play((current_track_index + 1) % tracks.size())
	_save_settings()

func set_track(index: int) -> void:
	play(index)
	_save_settings()

# ---------- Persistance ----------

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "enabled", music_enabled)
	cfg.set_value("audio", "volume_linear", volume_linear)
	cfg.set_value("audio", "track_index", current_track_index)
	cfg.save(SAVE_PATH)

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	music_enabled = cfg.get_value("audio", "enabled", true)
	volume_linear = cfg.get_value("audio", "volume_linear", 0.8)
	current_track_index = cfg.get_value("audio", "track_index", 0)

func _on_track_finished() -> void:
	# Lecture en boucle de la même piste
	if music_enabled:
		_player.play()


# ════════════════════════════════════════════════════════════════════
#  EFFETS SONORES (Audio/)
#  play_sfx("heal") etc. Les sons sont chargés à la première lecture ;
#  une liste = un son tiré au hasard. Un même son n'est pas relancé
#  plus d'une fois toutes les SFX_MIN_GAP secondes (butin en rafale).
#  « Toc » au clic : seulement les boutons à fond rectangulaire (menus, HUD),
#  cf. _has_rect_background(). Forcer : set_meta("click_sfx", true) ;
#  couper : set_meta("no_click_sfx", true).
# ════════════════════════════════════════════════════════════════════

const SFX_FILES := {
	"button": ["res://Audio/button_wood_1.wav", "res://Audio/button_wood_2.wav",
			"res://Audio/button_wood_3.wav", "res://Audio/button_wood_4.wav"],
	"validate": ["res://Audio/validation_Light.mp3"],
	"pickup": ["res://Audio/obejecGoIntoInvenatire.mp3"],
	"potion": ["res://Audio/potion-drink-3-540167.mp3"],
	"heal": ["res://Audio/healingMagic.mp3"],
	"magic": ["res://Audio/combatMagic.mp3"],
	"drain": ["res://Audio/steal ennergi.mp3"],
	"projectile": ["res://Audio/projectile.mp3"],
	"slash": ["res://Audio/dragon-studio-sword-slice-393847.mp3"],
	"sword": ["res://Audio/sword-sound-260274.mp3"],
	"smash": ["res://Audio/hammer-smash-effect-382731.mp3"],
}
## Réglage de volume par son (dB).
const SFX_DB := {"button": -8.0, "pickup": -3.0}
## Interrupteur général des bruitages (clics, butin, potions, sons des
## compétences en combat). La musique et les voix n'en dépendent pas.
const SFX_ENABLED := false
const SFX_MIN_GAP := 0.08
const SFX_VOICES := 8

var sfx_volume_db := 0.0
var _sfx_cache := {}
var _sfx_last := {}
var _sfx_players: Array[AudioStreamPlayer] = []


func play_sfx(id: String, pitch_jitter := 0.05) -> void:
	if not SFX_ENABLED:
		return
	var list: Array = SFX_FILES.get(id, [])
	if list.is_empty():
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_sfx_last.get(id, -10.0)) < SFX_MIN_GAP:
		return
	_sfx_last[id] = now
	var stream := sfx_stream(id, randi() % list.size())
	if stream == null:
		return
	play_stream(stream, SFX_DB.get(id, 0.0), pitch_jitter)


## Charge (une fois) un des sons de `id`.
func sfx_stream(id: String, idx := 0) -> AudioStream:
	var list: Array = SFX_FILES.get(id, [])
	if list.is_empty():
		return null
	var path: String = list[clampi(idx, 0, list.size() - 1)]
	if not _sfx_cache.has(path):
		_sfx_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _sfx_cache[path]


## Joue un AudioStream quelconque sur une voix libre (ou la plus ancienne).
func play_stream(stream: AudioStream, db := 0.0, pitch_jitter := 0.05) -> void:
	if stream == null or not SFX_ENABLED:
		return
	var p: AudioStreamPlayer = null
	for v in _sfx_players:
		if not v.playing:
			p = v
			break
	if p == null:
		if _sfx_players.size() < SFX_VOICES:
			p = AudioStreamPlayer.new()
			add_child(p)
		else:
			p = _sfx_players.pop_front()
		_sfx_players.append(p)
	p.stream = stream
	p.volume_db = sfx_volume_db + db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.play()


func _on_node_added(node: Node) -> void:
	if node is BaseButton:
		var b := node as BaseButton
		if not b.has_meta("_click_sfx_hooked"):
			b.set_meta("_click_sfx_hooked", true)
			b.pressed.connect(_on_any_button_pressed.bind(b))


func _on_any_button_pressed(b: BaseButton) -> void:
	if not is_instance_valid(b) or b.get_meta("no_click_sfx", false):
		return
	if b.get_meta("click_sfx", false) or _has_rect_background(b):
		play_sfx("button", 0.08)


const _HUD_BOX := "res://UI/UI boxes/UI_combat_itembox.png"

## Seuls les boutons à fond rectangulaire (menus, HUD) font « toc » :
##  - bouton du HUD posé sur le cadre d'objet (MapBagButtons.ensure_box) ;
##  - bouton non « flat » dont le style normal dessine un fond.
## Personnages, coffres, portraits, compétences… restent muets.
## Pour forcer : button.set_meta("click_sfx", true).
func _has_rect_background(b: BaseButton) -> bool:
	for n in b.find_children("*", "Sprite2D", true, false):
		var t := (n as Sprite2D).texture
		if t != null and t.resource_path == _HUD_BOX:
			return true
	if b is Button and not (b as Button).flat:
		var sb := b.get_theme_stylebox("normal")
		return sb != null and not (sb is StyleBoxEmpty)
	return false
