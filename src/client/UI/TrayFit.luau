--!strict
-- Widths in the build row (CommandBar): its slots, and the gold SHOP button that closes it (ShopSlot),
-- a little wider than a slot while there is anything left to get. The row must stay one row wherever
-- it can (2026-10-04: the build menu was too big; only the SHOP button shows, so it all stays on
-- one row), so on a phone the slots narrow first, then the SHOP button narrows to one slot's width,
-- and only then does the tray take a second row.
--
-- Numbers only (no widgets): tests/tray_fit.luau.
local TrayFit = {}

--- A phone tray slot: its usual width, and the narrowest it gets.
TrayFit.SLOT_MAX = 60.0
TrayFit.SLOT_MIN = 54.0
--- Gap between slots: the usual one, and the one of a tight row.
TrayFit.SEP = 8.0
TrayFit.SEP_TIGHT = 5.0
--- What a row holds besides its slots: the divider before the nukes and the tray's padding.
TrayFit.CHROME = 33.0
--- The SHOP button's width while there is anything left to get (2026-10-12: one button, where it
--- held a card for each locked unit; it is wider than a slot so it stands out).
TrayFit.SHOP_W = 72.0

--- The width the SHOP button wants with `n` items left to get (0: none, a slot's width will do).
function TrayFit.shop_width(n: number): number
	return if n > 0 then TrayFit.SHOP_W else 0.0
end

--- Builds in the first row of a tray of more than one (the barracks, the research center, the port, the
--- airport, the factory, the warship and the fighter); the posts, the SAM, the silo and the bombs come under them.
TrayFit.FIRST = 9
--- The narrowest slot of a tray of more than one row.
TrayFit.SLOT_MIN_ROWS = 48.0

--- The phone tray. `avail`: the width between the safe edges; `base`: the build and nuke slots everyone
--- has; `arsenal`: the unlocked Arsenal kinds; `locked`: the Arsenal items left to get.
--- Returns { slot_w, sep, shop_w, rows }: one row; two (the second with the Arsenal's); or three (the
--- Arsenal's and SHOP on their own).
function TrayFit.fit(avail: number, base: number, arsenal: number, locked: number): { [string]: any }
	local want = TrayFit.shop_width(locked)
	local function need(slots: number, slot_w: number, sep: number, shop_w: number): number
		return slots * (slot_w + sep) + (if shop_w > 0 then shop_w + sep else 0) + TrayFit.CHROME
	end
	local all = base + arsenal
	local slot_w, sep = TrayFit.SLOT_MAX, TrayFit.SEP
	if need(all, slot_w, sep, math.max(want, slot_w)) <= avail then
		return { slot_w = slot_w, sep = sep, shop_w = math.max(want, slot_w), rows = 1 }
	end
	sep = TrayFit.SEP_TIGHT
	-- the slots narrow, a pixel at a time
	while slot_w > TrayFit.SLOT_MIN and need(all, slot_w, sep, math.max(want, slot_w)) > avail do
		slot_w -= 1
	end
	if need(all, slot_w, sep, math.max(want, slot_w)) <= avail then
		return { slot_w = slot_w, sep = sep, shop_w = math.max(want, slot_w), rows = 1 }
	end
	for rows = 2, 3 do
		slot_w = TrayFit.SLOT_MAX
		local second = base - TrayFit.FIRST
		local function worst(): number
			local shop_w = math.max(want, slot_w)
			local a = need(TrayFit.FIRST, slot_w, sep, 0)
			if rows == 2 then
				return math.max(a, need(second + arsenal, slot_w, sep, shop_w))
			end
			return math.max(a, need(second, slot_w, sep, 0), need(arsenal, slot_w, sep, shop_w))
		end
		while slot_w > TrayFit.SLOT_MIN_ROWS and worst() > avail do
			slot_w -= 1
		end
		if rows == 3 or worst() <= avail then
			return { slot_w = slot_w, sep = sep, shop_w = math.max(want, slot_w), rows = rows }
		end
	end
	return { slot_w = slot_w, sep = sep, shop_w = want, rows = 3 }
end

return TrayFit
