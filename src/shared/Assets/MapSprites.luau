-- Arte propio de Overwar, dibujado por arte/propias.py; los ids los pone arte/propias_poner.py (2026-12-24).
-- The 2D map's sprites: structure plates and glyphs, unit sprites and the
-- status icons over the players' names.
return {
	--- 9 white glyphs of 64 x 64, a column per structure kind (Defs.S_*): City, Port, Factory, Defense
	--- Post, SAM Launcher, Missile Silo, Artillery, Airfield, Railgun
	icons = { id = "rbxassetid://72183735576136", cell = 64, cols = 9 },
	--- structure plates: the same 9 columns x 2 rows (0 whole shape -> rim colour, 1 inset
	--- shape -> fill colour), 112 px cells
	shapes = { id = "rbxassetid://129178762632258", cell = 112, cols = 9 },
	--- `shapes` with its two rows in ONE image (the fill white to grey, the rim a darker grey: one
	--- tint gives both), for a plate of one ImageLabel
	shapes_one = { id = "rbxassetid://103053633243074", cell = 112, cols = 9 },
	--- per structure kind (index kind + 1): the plate's size (x StructureLayer.ICON_SIZE) and the share
	--- of it the glyph spans (icon_fill / shape_scale of the plate)
	--- (the last two: the tank base and the air base, drawn on the barracks' plate)
	--- (then the research center on the barracks' plate, the anti-tank and anti-air posts on the post's, the airport on
	--- the port's)
	shape_scale = { 1.1, 1, 1.12, 1.1, 1.15, 1.3, 1.2, 1.35, 1.25, 1.1, 1.1, 1.1, 1.1, 1.1, 1.1 },
	icon_fill = { 0.72, 0.74, 0.74, 0.74, 0.8, 0.76, 0.82, 0.8, 0.86, 0.78, 0.78, 0.76, 0.74, 0.74, 0.78 },
	--- glyphs that are an image of their own (kind -> id), and the one of a barracks whose kind we
	--- don't know (a rival's, until spied on)
	own = { [0] = "rbxassetid://71159125072436", [9] = "rbxassetid://73631467253397", [10] = "rbxassetid://120395840871011", [11] = "rbxassetid://90482152576478", [14] = "rbxassetid://92707333695377", [12] = "rbxassetid://101600468970986", [13] = "rbxassetid://121577118572882" },
	unknown_barracks = "rbxassetid://120100133765601",
	--- the figures of the frontier (Map/TroopFx): 8 cells of 96, from above, facing right: soldier running (2),
	--- standing and stepping while he aims, tank (2), plane, muzzle flash; second row: soldier hit, soldier down, tank's wreck, blast, smoke
	figures = { id = "rbxassetid://116292590047956", cell = 96 },
	--- the upgrade tree: 30 glyphs of 128, 8 a row (Core/War.PERK), then hexagons of 256 at y 512:
	--- filled, outline, glow
	tree = { id = "rbxassetid://126207324413493", cell = 128, hex = 256, hex_y = 512 },
	--- unit sprites, cells of 64 (13 tiles across), 13 columns (transport, trade, warship, atom, hydrogen, mirv, sam, shell,
	--- warhead, train, carriage, carriage_loaded, radioactive bomb) x 2 rows:
	--- 0 territory colour, 1 border colour
	units = { id = "rbxassetid://100483510381467", cell = 64, cols = 13 },
	--- `units` with both rows in ONE image (territory pixels white, border pixels grey)
	units_one = { id = "rbxassetid://103569694807786", cell = 64, cols = 13 },
	--- ships and the cargo plane from above, bow to the right, one tint: transport, trade, warship,
	--- cargo plane, fighter (cells of 96)
	ships = { id = "rbxassetid://75237585806384", cell = 96 },
	--- the crown over the leader's name, full colour (256 px, pad 16)
	status = { id = "rbxassetid://90172606969183", cell = 256, cols = 1, pad = 16 },
	--- white 128 px masks of the same glyphs for the interface (UITheme.icon names; they take the
	--- place of Assets/UiIcons' and ArsenalArt.ui's for these keys)
	ui = {
		city = "rbxassetid://71159125072436",
		tankbase = "rbxassetid://73631467253397",
		airbase = "rbxassetid://120395840871011",
		soldier = "rbxassetid://71159125072436",
		tank = "rbxassetid://73631467253397",
		plane = "rbxassetid://120395840871011",
		barracks = "rbxassetid://120100133765601",
		sabotage = "rbxassetid://128841291214958",
		spy = "rbxassetid://128841291214958",
		mission = "rbxassetid://98287885848707",
		blitz = "rbxassetid://117833913084894",
		supply = "rbxassetid://131158005375987",
		tree = "rbxassetid://88134676240786",
		lab = "rbxassetid://90482152576478",
		antitank = "rbxassetid://101600468970986",
		antiair = "rbxassetid://121577118572882",
		airport = "rbxassetid://92707333695377",
		fighter = "rbxassetid://81632805762109",
		power = "rbxassetid://136660457671160",
		port = "rbxassetid://92839442580499",
		factory = "rbxassetid://119784277871485",
		defense = "rbxassetid://99060075838088",
		sam = "rbxassetid://75719404122245",
		silo = "rbxassetid://112282651514001",
		artillery = "rbxassetid://125222342380941",
		airfield = "rbxassetid://84129658005919",
		railgun = "rbxassetid://111828463027113",
		warship = "rbxassetid://89933472733834",
		atom = "rbxassetid://137576073235336",
		hydrogen = "rbxassetid://85322698949046",
		mirv = "rbxassetid://100976925021263",
		boat = "rbxassetid://72058538188274",
	},
}
