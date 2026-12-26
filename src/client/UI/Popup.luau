--!nonstrict
-- La base de las ventanas del lobby (UI/DailyReward y UI/Offers): el lobby oscurecido detrás y una placa en medio con
-- su botón de cerrar; tocar fuera también la cierra. Las piezas de dentro son las de ShopKit, en unidades de diseño.
--   Popup.init(self, ctx, nombre)   prepara `self` (un W.Control): self.card es la placa
--   Popup.place(self, w, h)         la coloca (unidades de diseño) y deja Kit.u a su medida
--   Popup.show(self) / Popup.hide(self)
local UITheme = require("./UITheme")
local W = require("./Widgets")
local Kit = require("./ShopKit")
local Signal = UITheme.core("Signal")

local Popup = {}

local new, px = Kit.new, Kit.px

function Popup.init(self: any, c: any, name: string)
	W.Control._init(self)
	self.ctx = c
	self.name = name
	self.closed = Signal.new()
	self.is_open = false
	self:set_anchors_and_offsets_preset(W.PRESET_FULL_RECT)
	self:set_mouse_filter(W.MOUSE_STOP)
	self:set_visible(false)
	self.dim = new("TextButton", {
		Name = "Fondo",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.fromRGB(4, 8, 12),
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	}, self.gui)
	self.dim.Activated:Connect(function()
		self:close()
	end)
	-- (un botón vacío: lo que se toca dentro no llega al fondo)
	self.card = new("TextButton", {
		Name = "Ventana",
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		ZIndex = 2,
	}, self.gui)
	self._pop = new("UIScale", {}, self.card)
	self._plate = Kit.plate(self.card, 1)
	self._plate.color(Kit.STEEL, 0.97, Kit.LINE, 0.6)
	local x = Kit.button(c, self.card, "dark", 20)
	x.label.Visible = false
	x.icon.Visible = true
	x.icon.Image = UITheme.icon("close") or ""
	x.press = function()
		self:close()
	end
	x.reach()
	self.x = x
end

function Popup.place(self: any, w: number, h: number)
	local ctx = self.ctx
	local s = UITheme.scale
	local a = ctx:clear_rect()
	local aw, ah = a.Width * s, a.Height * s
	-- (en pantallas grandes no crece más que lo demás del lobby)
	Kit.u = if ctx.compact then math.min(aw / (w + 24), ah / (h + 16)) else math.min(aw / 1240, ah / 690)
	local pw, ph = px(w), px(h)
	self.card.Position = UDim2.fromOffset(math.floor((a.Min.X + a.Width / 2) * s), math.floor((a.Min.Y + a.Height / 2) * s))
	self.card.Size = UDim2.fromOffset(pw, ph)
	self._plate.render(pw, ph, px(18))
	local xs = math.max(px(36), math.floor(UITheme.tap(0, 36 * s)))
	self.x.place(pw - xs - px(12), px(12), xs, xs, 16)
	self.x.label.Visible = false
end

function Popup.show(self: any)
	self.is_open = true
	self._gen = (self._gen or 0) + 1
	self:set_visible(true)
	self.card.Visible = true
	self.dim.BackgroundTransparency = 1
	Kit.tween(self.dim, 0.18, { BackgroundTransparency = 0.38 })
	self._pop.Scale = 0.92
	Kit.tween(self._pop, 0.26, { Scale = 1 }, Enum.EasingStyle.Back)
	self.ctx:sfx("open")
end

function Popup.hide(self: any)
	if not self.is_open then
		return
	end
	self.is_open = false
	self.ctx:sfx("close")
	self.card.Visible = false
	local gen = self._gen
	Kit.tween(self.dim, 0.14, { BackgroundTransparency = 1 })
	task.delay(0.15, function()
		if self._gen == gen and not self.is_open then
			self:set_visible(false)
		end
	end)
	self.closed:Fire()
end

--- Segundos como reloj: 1:02:03.
function Popup.clock(s: number): string
	local n = math.max(0, math.ceil(s))
	return string.format("%d:%02d:%02d", n // 3600, n // 60 % 60, n % 60)
end

return Popup
