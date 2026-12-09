## Diablito de color (Nivel 6): recibe DOBLE daño del arma correcta.
##   gris o verde -> dardo normal  |  rojo -> agua bendita  |  azul -> dardo de fuego
##
## Hereda de AmbushDevil: ataca al entrar en su zona. En la escalera usa zone_size
## para que ocupe todo el ancho y sea obligatorio.
## USO: pon DiablitoRojo/Azul/Verde.tscn, cambia el script de la raíz por este y elige "color".
class_name ColorDevil
extends AmbushDevil

enum DevilColor { GRIS, ROJO, AZUL, VERDE }

const WEAKNESS := {
	DevilColor.GRIS: Inventory.CERBATANA,
	DevilColor.ROJO: Inventory.AGUA_BENDITA,
	DevilColor.AZUL: Inventory.DARDO_FUEGO,
	DevilColor.VERDE: Inventory.CERBATANA,
}

@export var color: DevilColor = DevilColor.ROJO


func damage_from(weapon_id: String, base_damage: int) -> int:
	return base_damage * 2 if weapon_id == WEAKNESS[color] else base_damage


const COLOR_LABELS := { DevilColor.GRIS: "gris", DevilColor.ROJO: "rojo", DevilColor.AZUL: "azul", DevilColor.VERDE: "verde" }


## En el combate animado cada color usa el sprite de su diablito (gris = rojo, no hay arte gris).
func combat_data() -> EnemyData:
	catalog_id = _catalog_for_color()
	return super()


## Id del catálogo (enemy_catalog.gd) según el color. BossDevil lo cambia por "jefe".
func _catalog_for_color() -> String:
	return {DevilColor.AZUL: "azul", DevilColor.VERDE: "verde"}.get(color, "rojo")


func _fill_combat_look(data: EnemyData) -> void:
	data.weakness_action = WEAKNESS[color]
	data.color_name = COLOR_LABELS[color]
