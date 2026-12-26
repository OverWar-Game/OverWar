--!strict
-- El pack de iniciación (2026-12-26): Refuerzos, las Estrellas x2 y la Bomba radiactiva por 369 Robux (sueltos,
-- 477). Una sola vez por cuenta, para quien nunca ha pagado Robux y ya ha jugado algo, y solo si le sale más barato que
-- comprar suelto lo que aún no tiene (Purchases: starter_saves).
-- El plazo es de verdad: el reloj empieza la primera vez que la oferta está en su pantalla, corre DURATION_S y no
-- vuelve a empezar nunca. Se abre sola una única vez; después, solo con su botón del lobby.
-- La parte del servidor está en server/Purchases (starter_*).
local Starter = {}

--- Su producto (Data/Products): con id 0 no se ofrece.
Starter.PRODUCT = "starter_pack"
--- Lo que desbloquea (claves de Data/Arsenal). Lo que ya se tenga paga estrellas en su lugar
--- (Purchases.DUPLICATE_STARS_PER_ROBUX por cada Robux de su precio).
Starter.ITEMS = { "reinforce", "stars2x", "mega" }
Starter.DURATION_S = 48 * 3600
--- Una compra aún vale este rato después del final (abierta a tiempo y pagada tarde).
Starter.GRACE_S = 15 * 60

return Starter
