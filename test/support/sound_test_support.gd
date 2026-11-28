## `SoundManager.play()` only queues a sound while one of its players is free,
## and a player frees itself when its clip *finishes* - in real audio time. The
## runners advance game time far faster than that, so the suites before one can
## leave every player busy and the queue silently refuses the sound. A test that
## asserts on the queue calls this first, so it does not depend on suite order.
class_name SoundTestSupport
extends RefCounted


static func release_all_players() -> void:
	for player in SoundManager.get_children():
		if player is AudioStreamPlayer and not SoundManager.players_available.has(player):
			player.stop()
			SoundManager.players_available.append(player)
		elif player is AudioStreamPlayer2D and not SoundManager.players_available2d.has(player):
			player.stop()
			SoundManager.players_available2d.append(player)
