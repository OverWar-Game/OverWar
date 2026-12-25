-- Lo que usa la intro (UI/IntroScene y UI/Intro). Los modelos y las texturas son propios, hechos por
-- arte/intro/modelos.py y arte/intro/texturas.py; los sonidos y la música son de la biblioteca de Roblox
-- con licencia (Pro Sound Effects y APM).
--
-- meshes[nombre] = { id, tamaño, centro (en las coordenadas del modelo, morro hacia -Z), color, luminoso }.
-- El importador giró todo media vuelta sobre Y: cada pieza va en base * CFrame.new(centro) * media vuelta.
local V = Vector3.new
local C = Color3.fromRGB

return {
	meshes = {
		barco_casco = { 129910263590953, V(24.7, 26.2, 213), V(0, 6.1, -6.5), C(52, 60, 70) },
		barco_torre = { 85671937189637, V(22.26, 51.6, 146.55), V(0, 34.8, 12.875), C(74, 84, 96) },
		barco_canon = { 93984690390293, V(10.5, 5.7, 31.075), V(0, 2.85, -8.537), C(66, 76, 88) },
		barco_luz = { 92562156444970, V(19.4, 10.8, 81.4), V(0, 18.95, 8), C(255, 170, 90), true },
		barco_rojo = { 75121024013253, V(14, 27.3, 51.55), V(0, 47.8, 11.675), C(255, 40, 30), true },
		caza_cuerpo = { 70826456263402, V(34.56, 10.2, 44), V(0, 3.5, 0), C(58, 68, 82) },
		caza_cristal = { 89494948737578, V(2.1, 2.5, 11.2), V(0, 1.25, -9.2), C(240, 190, 90) },
		misil_cuerpo = { 75904107733888, V(4.6, 40.2, 4.6), V(0, 0.1, 0), C(206, 214, 224) },
		misil_oscuro = { 115693245221971, V(7.608, 9.8, 7.608), V(0, -16.9, 0), C(40, 48, 60) },
		misil_banda = { 120831379314161, V(4.72, 17.4, 4.72), V(0, -1, 0), C(222, 170, 72) },
		silo_brocal = { 90625181214351, V(30, 48.9, 30), V(0, -21.55, 0), C(92, 100, 110) },
		silo_franja = { 80924987547670, V(29.96, 1.18, 29.96), V(0, 1.83, 0), C(222, 170, 72) },
		silo_tapa = { 136398488122697, V(10.3, 2.6, 20.6), V(5.15, 1.3, 0), C(70, 78, 90) },
		silo_tapa_franja = { 133747134981425, V(0.9, 0.3, 19.6), V(0.45, 1.98, 0), C(222, 170, 72) },
		isla_roca = { 122460878771504, V(327.909, 93.384, 369.729), V(0.39, 31.892, 18.649), C(54, 62, 74) },
		isla_llano = { 108363970522428, V(260.632, 2.695, 285.611), V(3.214, 15.489, 14.762), C(74, 82, 92) },
		isla_hierba = { 106393683581998, V(277.51, 48.636, 309.68), V(-2.903, 31.74, 15.758), C(44, 62, 58) },
		base_muro = { 82062954400132, V(157.595, 29, 30), V(-10.703, 14.5, 0.5), C(86, 96, 108) },
		base_techo = { 72123575799974, V(155.5, 54, 34), V(-13.25, 27, 0), C(58, 66, 78) },
		base_luz = { 111624217839938, V(147, 33.85, 22.65), V(-11.5, 19.575, -3.525), C(255, 196, 96), true },
		radar_plato = { 99655891343297, V(19.2, 18.908, 8.65), V(0, 0, 3.825), C(150, 160, 172) },
	},

	cloud1 = "rbxassetid://122591036438647",
	cloud2 = "rbxassetid://96902619255425",
	smoke = "rbxassetid://100654249314683",
	glow = "rbxassetid://131337220283096",

	--- nombre = { id, volumen, segundo en que empieza a sonar (se salta el silencio del archivo) }
	sounds = {
		sea = { 9112878531, 0.5 },
		beep = { 9117060548, 0.35 },
		radio = { 9118027586, 0.4 },
		static = { 9118026602, 0.3 },
		thunder = { 9126099928, 0.8, 0.5 },
		horn = { 9119077419, 0.55 },
		button = { 9126028575, 0.9, 1.4 },
		impact = { 9116329927, 0.9 },
		switch = { 9126027917, 0.8, 0.45 },
		hatch = { 9114583503, 0.6 },
		klaxon = { 9119662934, 0.35 },
		launch = { 12222084, 0.7 },
		jet = { 9113065312, 0.8, 2.3 },
		whoosh = { 9114377097, 0.6, 0.5 },
		rise = { 9125357797, 0.6, 0.6 },
		dive = { 9126232049, 0.7 },
		heart = { 9043365842, 0.75, 0.05 },
		drone = { 9114353038, 0.6 },
		cannon = { 9114840880, 0.8 },
		splash = { 9120589380, 0.75, 0.1 },
	},
	--- Nadie dice palabras (the owner): un murmullo mientras se escribe el subtítulo, igual en todos los idiomas.
	--- Sílabas sin sentido hechas con la voz de Roblox (AudioTextToSpeech). { id, segundos }
	murmurs = {
		fleet = { { 128718489281600, 3.88 }, { 114757213218631, 3.91 }, { 135055723562421, 3.47 } },
		base = { { 100840729778042, 2.96 }, { 106357668686512, 3.17 }, { 96877852141632, 3.31 } },
	},
	--- Las teclas que escriben los subtítulos (golpes cortos: suena una por letra). { id, volumen, empieza en }
	keys = { { 9120300134, 0.32, 0.05 }, { 9120300066, 0.32, 0.1 } },
	--- Thunder Troops E (Gregor F. Narholz, APM): entra al pulsar el botón, en `at`; su último golpe cae
	--- 16,5 s después, sobre la pregunta
	music = { 1848097665, 0.42, 13.8 },
}
