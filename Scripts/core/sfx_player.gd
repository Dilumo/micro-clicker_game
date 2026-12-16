# sfx_player.gd (autoload SfxPlayer)
# Toca sons de interface sem posição (os AudioStreamPlayer2D das cenas mudavam de volume
# e de lado conforme o lugar da janela na tela). Pool fixo de players, sem criar nós por som,
# e o mesmo som não repete em menos de MIN_REPEAT_MS (rajadas de mensagens, cliques rápidos).
#
# Uso sem depender deste autoload: Sfx.play(meu_player) (Scripts/core/sfx.gd), que cai
# no player da própria cena se o SfxPlayer não existir.
extends Node

const POOL_SIZE := 8
const MIN_REPEAT_MS := 60

var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last_played: Dictionary = {}  # stream -> ticks_msec


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL_SIZE:
		var p := AudioStreamPlayer.new()
		p.bus = &"Master"
		add_child(p)
		_players.append(p)


## Toca um stream. volume_db e pitch opcionais. Devolve false se foi ignorado (repetição).
func play(stream: AudioStream, volume_db: float = 0.0, pitch: float = 1.0) -> bool:
	if stream == null:
		return false
	var now := Time.get_ticks_msec()
	if now - int(_last_played.get(stream, -100000)) < MIN_REPEAT_MS:
		return false
	_last_played[stream] = now
	var p := _players[_next]
	_next = (_next + 1) % POOL_SIZE
	p.stream = stream
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.play()
	return true


## Toca o stream de um player da cena (2D ou não), usando o volume dele.
func play_from(player: Node) -> bool:
	if player == null or not ("stream" in player):
		return false
	return play(player.stream, player.volume_db, player.pitch_scale)

