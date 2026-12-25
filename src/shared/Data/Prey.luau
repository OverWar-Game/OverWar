--!strict
-- Las presas del lobby (UI/LobbyPrey): aparatos que cruzan la pantalla de vez en cuando y dan unas
-- pocas estrellas a quien los derriba. El cliente dice qué ha derribado; el servidor (server/Prey)
-- paga dentro de estos topes, así que un cliente trucado gana como mucho HOUR_CAP a la hora (una
-- hora de juego normal da unas 3.300).
local Prey = {}

export type Kind = { stars: number, weight: number, speed: number }

--- `speed`: segundos en cruzar una pantalla de 1.280 puntos
Prey.KINDS = {
	drone = { stars = 10, weight = 60, speed = 9.5 },
	plane = { stars = 15, weight = 34, speed = 5.6 },
	gold = { stars = 75, weight = 6, speed = 4.4 },
} :: { [string]: Kind }
Prey.ORDER = { "drone", "plane", "gold" }

--- Segundos entre una presa y la siguiente, y hasta la primera al llegar al lobby.
Prey.GAP = { 18, 45 }
Prey.FIRST = { 7, 14 }
--- Entre dos premios (servidor), y entre dos aviones dorados.
Prey.PAY_GAP_S = 10
Prey.GOLD_GAP_S = 300
--- Lo más que se gana en una hora.
Prey.HOUR_CAP = 300

return Prey
