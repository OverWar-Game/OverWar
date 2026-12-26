--!strict
-- La recompensa diaria (2026-12-25): gratis, una al día, con más estrellas cada día seguido y una caja de campaña
-- el séptimo; luego vuelve a empezar. Los días son los de UTC, iguales para todos. Saltarse un día no pierde la racha
-- (GAP): quien entra cada tarde a una hora distinta puede caer en días UTC no seguidos. Donde Roblox restringe los
-- objetos al azar (PolicyService), CRATE_STARS estrellas en vez de la caja.
--
-- En el registro de compras (server/Purchases): daily = { day = último día cobrado, n = días seguidos cobrados }.
local Daily = {}

Daily.DAYS = 7
--- Una partida normal da unas 1.000 estrellas: la semana entera son unas siete, sin sustituir a jugar.
Daily.STARS = { 300, 450, 600, 800, 1000, 1500, 2000 }
--- La caja del séptimo día (Data/Crates) y lo que se da en su lugar (su precio en estrellas).
Daily.CRATE = "campaign"
Daily.CRATE_STARS = 3500
--- Días que pueden pasar desde el último cobro sin perder la racha.
Daily.GAP = 2

--- El día UTC del momento `t` (segundos unix).
function Daily.day(t: number): number
	return math.floor(t / 86400)
end

--- Segundos que faltan para el siguiente día UTC.
function Daily.left(t: number): number
	return 86400 - math.floor(t) % 86400
end

--- La casilla (1..DAYS) del `n`-ésimo día seguido.
function Daily.step(n: number): number
	return (math.max(n, 1) - 1) % Daily.DAYS + 1
end

--- Cómo va `d` (lo guardado, o nil) el día `today`: (se puede cobrar, el número del día que toca o, si ya se ha
--- cobrado hoy, el del cobrado).
function Daily.state(d: any, today: number): (boolean, number)
	if d == nil or today - d.day > Daily.GAP then
		return true, 1
	end
	if today <= d.day then
		return false, d.n
	end
	return true, d.n + 1
end

--- Lo que da el día `n`: (estrellas, ¿caja?). `crates`: puede recibir cajas.
function Daily.reward(n: number, crates: boolean): (number, boolean)
	local step = Daily.step(n)
	local stars = Daily.STARS[step]
	if step < Daily.DAYS then
		return stars, false
	end
	return if crates then stars else stars + Daily.CRATE_STARS, crates
end

return Daily
