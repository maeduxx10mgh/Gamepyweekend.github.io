## Paleta ÚNICA de las cinemáticas. Ningún color es inventado: todos salen del arte o del
## código del juego (se indica de dónde). Úsala con:
##   const PAL := preload("res://scripts/cinematics/cinematic_palette.gd")
##   rect.color = PAL.BLACK
extends RefCounted

# Fondo (project.godot: default_clear_color)
const BLACK := Color(0.05, 0.04, 0.05)

# Piedra de la iglesia (muestreado de assets/sprites/env/battle_bg.png)
const STONE := Color("3a2e32")
const STONE_DARK := Color("241c20")
## Multiplicador para oscurecer el fondo de la iglesia (luz de antorcha contra la oscuridad)
const CHURCH_DIM := Color(0.55, 0.5, 0.55)

# Diablos (boss_devil.gd: gris -> rojo -> azul)
const DEVIL_GRAY := Color(0.6, 0.6, 0.6)
const DEVIL_RED := Color(0.9, 0.15, 0.1)
const DEVIL_BLUE := Color(0.15, 0.4, 0.95)

# Fuego (combat / burnable_wood) y llama (muestreado de assets/sprites/fx/flame.png)
const FIRE := Color(1.0, 0.45, 0.1)
const FLAME_LIGHT := Color("ffeb6e")

# Madera y ladrillo (burnable_wood.gd / last_brick.gd)
const WOOD := Color(0.45, 0.28, 0.12)
const BRICK := Color(0.65, 0.3, 0.2)

# Poncho del hijo de Cantuña (muestreado de assets/sprites/player/RUN PONCHO3.png)
const PONCHO := Color("b76e40")

# Texto: igual que el HUD (blanco con contorno negro de 4 px)
const TEXT := Color(1, 1, 1)
const TEXT_OUTLINE := Color(0, 0, 0)
const TEXT_DIM := Color(1, 1, 1, 0.6)

# Voces de las cinemáticas (quién habla)
## Padre (alma de Cantuña): luz cálida de vela (= FLAME_LIGHT, de fx/flame.png)
const VOICE_FATHER := Color("ffeb6e")
## Diablo: rojo claro del diablito (muestreado de assets/sprites/enemys/DiablitoRojo.png)
const VOICE_DEVIL := Color("f73e39")

# Sala del jefe (cinemática boss_entrance)
## Iglesia a oscuras: CHURCH_DIM con todas las antorchas apagadas (x0.18)
const CHURCH_DARK := Color(0.1, 0.08, 0.1)
## Ojos del diablo mayor (muestreado de assets/sprites/enemys/Jefe.png, cuadro 1)
const BOSS_EYE := Color("ecdc2f")
## Tinte del jefe según su color (boss_devil.gd: TINT; su arte solo existe en rojo)
const BOSS_TINT_GRAY := Color(0.62, 0.62, 0.68)
const BOSS_TINT_BLUE := Color(0.45, 0.6, 1.5)
## Luz del alma en la jaula (scenes/nivel7_jefe.tscn: nodo LuzAlma)
const SOUL_LIGHT := Color(0.5, 0.9, 1.0)

# Final del juego (cinemática final)
## Voz del hijo (el jugador): blanco, como los textos del HUD
const VOICE_SON := Color(1, 1, 1)
## Iglesia ya sin maldición: el arte de battle_bg.png sin oscurecer (luz real del dibujo)
const CHURCH_LIT := Color(1, 1, 1)
