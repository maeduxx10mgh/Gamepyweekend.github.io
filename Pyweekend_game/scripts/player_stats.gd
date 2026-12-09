## Vida del jugador durante el combate animado (scripts/combat/combat_ui.gd).
## Es estática (como Inventory y GameState): no hay que añadirla a ninguna escena.
## combat_manager.gd la reinicia al empezar cada combate.
class_name PlayerStats
extends RefCounted

const DEFAULT_MAX_HP := 30

static var max_hp: int = DEFAULT_MAX_HP
static var hp: int = DEFAULT_MAX_HP


## Deja al jugador con la vida llena (new_max <= 0 = conserva el máximo actual).
static func reset(new_max: int = 0) -> void:
	if new_max > 0:
		max_hp = new_max
	hp = max_hp


static func is_dead() -> bool:
	return hp <= 0
