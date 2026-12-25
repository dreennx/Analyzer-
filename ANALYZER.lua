--[[
   Roblox Public Profile Analyzer  v3.9.3
  Versión publicada en GitHub: v3.4
   © 2024-2026 dreennx — Todos los derechos reservados.
   ---------------------------------------------------------------
   Cambios en v3.9.3 (sobre v3.9.2) — UI PREMIUM + ANIMACIONES + CORRECCIONES:
     • NX Scan (3 nodos) corre SIEMPRE, incluso con animaciones OFF.
       Es la animación identitaria; solo las decorativas respetan el toggle.
     • Transición entre tabs mejorada: la pestaña que sale hace fade-out
       rápido (0.1s) antes de que entre la nueva con su smoosh + fade-in.
     • Aparición escalonada de tarjetas (stagger): cada tarjeta en render()
       entra con delay incremental de 60ms (slide Y +8 + fade), textos
       0.05s después del fondo. Solo en entrada fresca (no re-render tema).
     • Smoosh drag snappier: rebote al soltar con Back Out 0.38s (era 0.5s).
     • Hover en botones: UIStroke con fade suave (0.12s in / 0.15s out)
       al pasar/salir el cursor. Registrado con themed().
     • FIX: Shield.setFlag callback ya NO escribe detalle técnico en la
       barra de estado. Muestra "nombre: No disponible" en vez del error.
     • FIX: themed() añadido a TODAS las tarjetas de Análisis (advCard,
       tCard, aCard, summaryLbl, addNoteCard, addScoreBar) + tabBar
       scrollbar. Los colores ahora se actualizan al cambiar tema en vivo.
     • FIX: emoji 🔤 en Username Decoder (renderizaba como □ en Gotham)
       reemplazado por glifo ▸.
     • UIStroke unificado: tarjetas normales con C.border/1/0.5, destacadas
       (Puntuaciones, Intel) con C.accent/1.2/0.35. Todas con themed().
     • UICorner unificado: tarjetas 8px, botones/chips 6px. Score bars
       con corners 7px en track y fill + mínimo visual para scores < 5%.
   ---------------------------------------------------------------
   Historial completo v3.0.0 – v3.9.2 omitido por brevedad.
--]]

-- ====================== SERVICIOS ======================
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
-- Pasarela: con "Animaciones" apagado (activo = false) todo cambio es inmediato y los
-- latidos infinitos no se mueven. Así ningún efecto suelto se salta el ajuste.
local TweenService = { real = game:GetService("TweenService"), activo = true }
function TweenService:Create(inst, info, props)
	if not self.activo then
		if info.RepeatCount < 0 or info.Reverses then
			local quieto = {}
			for k in pairs(props) do quieto[k] = inst[k] end
			props = quieto
		end
		info = TweenInfo.new(0)
	end
	return self.real:Create(inst, info, props)
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

_G.NXServices = {
-- NX·d7e3a © dreennx
	Players = Players,
	HttpService = HttpService,
	UserInputService = UserInputService,
	TweenService = TweenService,
	RunService = game:GetService("RunService"),
}

do
	_G._NX_OWNER = "dreennx"
	_G._NX_SIG = "d7e3a-9f2b1-4a8c2-e5d07-b3f19"
end

-- Recurso gráfico generado para las búsquedas. Se carga como asset local del
-- executor, evitando componer la lupa con Frames y manteniendo bordes limpios.
_G.NXSearchIcon = ""
pcall(function()
	local loadIcon = getsynasset or getcustomasset
	if type(loadIcon) ~= "function" then return end
	-- Rutas candidatas: primero relativas al workspace del executor (portables
	-- entre máquinas y entre executors), luego la ruta absoluta como último
	-- recurso. La primera que devuelva un asset no vacío gana; si ninguna
	-- existe, se queda en "" y la lupa simplemente no se dibuja (degradación
	-- limpia, sin romper la barra de búsqueda).
	-- Rutas RELATIVAS al workspace del executor (portables entre máquinas y
	-- entre executors). Sin rutas absolutas: en otro PC el usuario tendría que
	-- recompilar el chunk. Si ninguna existe el icono queda vacío y degrada.
	local candidates = {
		"Analyzer Search Icon.png",
		"Scripts/Analyzer Search Icon.png",
		"NX/Analyzer Search Icon.png",
	}
	for _, path in ipairs(candidates) do
		local ok, asset = pcall(loadIcon, path)
		if ok and type(asset) == "string" and asset ~= "" then
			_G.NXSearchIcon = asset
			break
		end
	end
end)

-- ====================== PERSISTENCIA (archivo) ======================
-- Si el executor tiene sistema de archivos, guardamos el tema elegido.
-- (Nombres de archivo inlineados: NO gastar locals de raíz — el chunk roza el
--  límite de 200 registros de Luau por el módulo de head tags del final.)
local hasFS = (type(writefile) == "function")
	and (type(readfile) == "function")
	and (type(isfile) == "function")

-- DEFAULT de primera vez: tema Ayu.
-- (Nota: en cliente/executor NO existe DataStore — eso es solo servidor;
--  la persistencia correcta es por archivo, que es lo que hacemos aquí.)
local store = { theme = "ayu", headTags = true, animations = true, ownTag = true, introEnabled = true, introSeen = false, advanced = false, opsec = true }

-- Guardado ROBUSTO: escribe el archivo principal + una COPIA DE RESPALDO
-- (.bak.json). Si el principal se corrompe, loadStore() recupera del backup.
-- Falla en silencio si el executor no tiene sistema de archivos.
local function saveStore()
	if not hasFS then return end
	pcall(function()
		local json = HttpService:JSONEncode(store)
		writefile("ProfileAnalyzer_data.json", json)
		writefile("ProfileAnalyzer_data.bak.json", json)
	end)
end

local function loadStore()
	_G.NXYaUsado = false                                  -- true si había ajustes guardados
	if not hasFS then return end
	pcall(function()
		local raw
		if isfile("ProfileAnalyzer_data.json") then raw = readfile("ProfileAnalyzer_data.json") end
		local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
		-- principal vacío/corrupto → intenta el respaldo
		if (not ok or type(decoded) ~= "table") and isfile("ProfileAnalyzer_data.bak.json") then
			ok, decoded = pcall(function() return HttpService:JSONDecode(readfile("ProfileAnalyzer_data.bak.json")) end)
		end
		if ok and type(decoded) == "table" then
			-- Mezcla GENÉRICA: cualquier clave guardada pisa el default. Así las
			-- futuras configuraciones se persisten solas sin tocar este loader.
			for k, v in pairs(decoded) do store[k] = v end
			_G.NXYaUsado = true
		end
	end)
end
loadStore()

-- ====================== REGISTRO DE FALLOS ======================
-- La consola se pierde al cerrar Roblox: los fallos críticos quedan también en
-- NX_registro.txt (carpeta del executor), con una línea de estado cada 30 min.
-- Solo local, máximo 400 líneas. No guarda claves ni URLs.
do
	local R, ARCHIVO, MAX = { lineas = {} }, "NX_registro.txt", 400
	_G.NXRegistro = R
	pcall(function()
		if not (hasFS and isfile(ARCHIVO)) then return end
		for l in readfile(ARCHIVO):gmatch("[^\r\n]+") do R.lineas[#R.lineas + 1] = l end
	end)
	local pendiente = false
	local function guardar()                              -- como mucho una escritura cada 5 s
		if pendiente or not hasFS then return end
		pendiente = true
		task.delay(5, function()
			pendiente = false
			if _G.NXRegistro == R then pcall(writefile, ARCHIVO, table.concat(R.lineas, "\n")) end
		end)
	end
	function R.anotar(txt)
		txt = tostring(txt):gsub("https?://%S+", "(url)"):gsub("%s+", " "):sub(1, 240)
		if txt == R.ultimo then                           -- el mismo fallo seguido: solo se cuenta
			R.veces = R.veces + 1
			R.lineas[#R.lineas] = R.base .. " (x" .. R.veces .. ")"
		else
			R.ultimo, R.veces = txt, 1
			R.base = os.date("%Y-%m-%d %H:%M:%S") .. "  " .. txt
			R.lineas[#R.lineas + 1] = R.base
			while #R.lineas > MAX do table.remove(R.lineas, 1) end
		end
		guardar()
	end
	function R.fallo(txt)
		warn("[NX Analyzer] " .. tostring(txt))
		pcall(R.anotar, "FALLO " .. tostring(txt))
	end
	local function vigente() return _G.NXRegistro == R and _G.NXAlive ~= false end
	-- Motivo de la desconexión (inactividad, red, expulsión...).
	pcall(function()
		local conn
		conn = game:GetService("GuiService").ErrorMessageChanged:Connect(function(m)
			if not vigente() then conn:Disconnect(); return end
			if type(m) == "string" and m ~= "" then pcall(R.anotar, "ROBLOX " .. m) end
		end)
	end)
	task.spawn(function()
		pcall(R.anotar, "Inicio")
		local t0 = os.clock()
		while true do
			task.wait(1800)
			if not vigente() then return end
			pcall(function()
				R.anotar(string.format("Activo %.1f h, memoria %d MB", (os.clock() - t0) / 3600,
					game:GetService("Stats"):GetTotalMemoryUsageMb()))
			end)
		end
	end)
end
TweenService.activo = store.animations ~= false


-- ====================== TEMAS ======================
-- 'onAccent' = texto que va ENCIMA del acento (debe contrastar con él).
local THEMES = {
	negro = {
		bg=Color3.fromRGB(26,27,30), card=Color3.fromRGB(34,36,39), input=Color3.fromRGB(30,31,34),
		surface=Color3.fromRGB(34,36,39), surfaceHover=Color3.fromRGB(42,44,48), elevated=Color3.fromRGB(46,48,53),
		link=Color3.fromRGB(26,27,30), neutral=Color3.fromRGB(40,42,46), border=Color3.fromRGB(58,60,66),
		divider=Color3.fromRGB(50,52,58),textDisabled=Color3.fromRGB(85,87,94),
		accent=Color3.fromRGB(224,226,230), onAccent=Color3.fromRGB(26,27,30),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(240,178,50), bad=Color3.fromRGB(237,66,69),
		text=Color3.fromRGB(224,225,228), subtext=Color3.fromRGB(139,141,148),
		modalBg=Color3.fromRGB(30,31,34), modalStep=Color3.fromRGB(26,27,30),
		_glow = true,
	},
	azul = {
		bg=Color3.fromRGB(18,24,42), card=Color3.fromRGB(28,36,62), input=Color3.fromRGB(24,30,54),
		surface=Color3.fromRGB(28,36,62), surfaceHover=Color3.fromRGB(36,44,72), elevated=Color3.fromRGB(40,50,82),
		link=Color3.fromRGB(18,24,42), neutral=Color3.fromRGB(38,48,80), border=Color3.fromRGB(52,64,100),
		divider=Color3.fromRGB(44,56,90),textDisabled=Color3.fromRGB(80,90,120),
		accent=Color3.fromRGB(88,101,242), onAccent=Color3.fromRGB(255,255,255),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(240,178,50), bad=Color3.fromRGB(237,66,69),
		text=Color3.fromRGB(240,240,245), subtext=Color3.fromRGB(160,165,185),
		modalBg=Color3.fromRGB(22,28,50), modalStep=Color3.fromRGB(16,22,40),
	},
	verde = {
		bg=Color3.fromRGB(14,22,16), card=Color3.fromRGB(22,34,26), input=Color3.fromRGB(20,30,23),
		surface=Color3.fromRGB(22,34,26), surfaceHover=Color3.fromRGB(30,44,34), elevated=Color3.fromRGB(34,50,38),
		link=Color3.fromRGB(14,22,16), neutral=Color3.fromRGB(30,46,34), border=Color3.fromRGB(44,66,50),
		divider=Color3.fromRGB(38,56,42),textDisabled=Color3.fromRGB(75,95,80),
		accent=Color3.fromRGB(60,220,130), onAccent=Color3.fromRGB(8,16,10),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(230,190,90), bad=Color3.fromRGB(230,100,100),
		text=Color3.fromRGB(225,235,228), subtext=Color3.fromRGB(120,140,128),
		modalBg=Color3.fromRGB(18,28,20), modalStep=Color3.fromRGB(14,22,16),
	},
	tor = {
		bg=Color3.fromRGB(10,3,16), card=Color3.fromRGB(28,11,47), input=Color3.fromRGB(20,7,34),
		surface=Color3.fromRGB(28,11,47), surfaceHover=Color3.fromRGB(40,16,68), elevated=Color3.fromRGB(50,20,82),
		link=Color3.fromRGB(10,3,16), neutral=Color3.fromRGB(35,14,55), border=Color3.fromRGB(65,30,100),
		divider=Color3.fromRGB(50,22,78),textDisabled=Color3.fromRGB(90,65,115),
		accent=Color3.fromRGB(124,58,237), onAccent=Color3.fromRGB(255,255,255),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(230,180,90), bad=Color3.fromRGB(235,95,95),
		text=Color3.fromRGB(232,226,245), subtext=Color3.fromRGB(150,135,168),
		modalBg=Color3.fromRGB(14,4,22), modalStep=Color3.fromRGB(8,2,14),
		_glow = true,
	},
	rojo = {
		bg=Color3.fromRGB(24,14,16), card=Color3.fromRGB(38,22,25), input=Color3.fromRGB(32,18,21),
		surface=Color3.fromRGB(38,22,25), surfaceHover=Color3.fromRGB(48,30,34), elevated=Color3.fromRGB(54,34,38),
		link=Color3.fromRGB(24,14,16), neutral=Color3.fromRGB(50,28,32), border=Color3.fromRGB(76,42,48),
		divider=Color3.fromRGB(62,36,40),textDisabled=Color3.fromRGB(100,72,78),
		accent=Color3.fromRGB(237,66,69), onAccent=Color3.fromRGB(255,255,255),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(230,180,90), bad=Color3.fromRGB(255,90,90),
		text=Color3.fromRGB(240,228,230), subtext=Color3.fromRGB(165,135,140),
		modalBg=Color3.fromRGB(28,16,19), modalStep=Color3.fromRGB(22,12,14),
	},
	morado = {
		bg=Color3.fromRGB(20,16,32), card=Color3.fromRGB(30,24,48), input=Color3.fromRGB(26,20,42),
		surface=Color3.fromRGB(30,24,48), surfaceHover=Color3.fromRGB(40,32,60), elevated=Color3.fromRGB(46,38,68),
		link=Color3.fromRGB(20,16,32), neutral=Color3.fromRGB(42,32,66), border=Color3.fromRGB(62,48,98),
		divider=Color3.fromRGB(52,40,80),textDisabled=Color3.fromRGB(88,76,115),
		accent=Color3.fromRGB(170,110,255), onAccent=Color3.fromRGB(255,255,255),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(230,180,90), bad=Color3.fromRGB(235,95,95),
		text=Color3.fromRGB(232,226,245), subtext=Color3.fromRGB(150,138,175),
		modalBg=Color3.fromRGB(24,18,38), modalStep=Color3.fromRGB(18,14,28),
	},
	cyan = {
		bg=Color3.fromRGB(12,22,24), card=Color3.fromRGB(18,34,37), input=Color3.fromRGB(16,30,33),
		surface=Color3.fromRGB(18,34,37), surfaceHover=Color3.fromRGB(26,44,48), elevated=Color3.fromRGB(30,50,54),
		link=Color3.fromRGB(12,22,24), neutral=Color3.fromRGB(26,46,50), border=Color3.fromRGB(38,68,74),
		divider=Color3.fromRGB(32,56,62),textDisabled=Color3.fromRGB(68,96,100),
		accent=Color3.fromRGB(0,220,210), onAccent=Color3.fromRGB(6,18,18),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(230,180,90), bad=Color3.fromRGB(235,95,95),
		text=Color3.fromRGB(224,238,238), subtext=Color3.fromRGB(120,150,150),
		modalBg=Color3.fromRGB(14,26,28), modalStep=Color3.fromRGB(10,20,22),
	},
	rosa = {
		bg=Color3.fromRGB(26,16,22), card=Color3.fromRGB(40,24,34), input=Color3.fromRGB(34,20,28),
		surface=Color3.fromRGB(40,24,34), surfaceHover=Color3.fromRGB(52,32,44), elevated=Color3.fromRGB(58,36,50),
		link=Color3.fromRGB(26,16,22), neutral=Color3.fromRGB(52,30,44), border=Color3.fromRGB(78,46,66),
		divider=Color3.fromRGB(64,38,54),textDisabled=Color3.fromRGB(105,78,92),
		accent=Color3.fromRGB(255,110,190), onAccent=Color3.fromRGB(28,10,20),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(230,180,90), bad=Color3.fromRGB(235,95,95),
		text=Color3.fromRGB(245,228,238), subtext=Color3.fromRGB(170,135,155),
		modalBg=Color3.fromRGB(30,18,26), modalStep=Color3.fromRGB(24,14,20),
		_glow = true,
	},
	arctic = {
		bg=Color3.fromRGB(3,9,20), card=Color3.fromRGB(7,22,42), input=Color3.fromRGB(5,18,35),
		surface=Color3.fromRGB(11,37,80), surfaceHover=Color3.fromRGB(16,48,100), elevated=Color3.fromRGB(10,30,65),
		link=Color3.fromRGB(3,9,20), neutral=Color3.fromRGB(8,25,55), border=Color3.fromRGB(10,76,163),
		divider=Color3.fromRGB(8,55,120),textDisabled=Color3.fromRGB(60,85,120),
		accent=Color3.fromRGB(85,201,240), onAccent=Color3.fromRGB(2,6,14),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(240,190,60), bad=Color3.fromRGB(237,80,80),
		text=Color3.fromRGB(210,225,240), subtext=Color3.fromRGB(120,145,175),
		modalBg=Color3.fromRGB(2,6,16), modalStep=Color3.fromRGB(1,4,12),
		_glow = true,
	},
	naranja = {
		bg=Color3.fromRGB(26,18,10), card=Color3.fromRGB(40,28,16), input=Color3.fromRGB(34,24,14),
		surface=Color3.fromRGB(40,28,16), surfaceHover=Color3.fromRGB(52,36,22), elevated=Color3.fromRGB(58,42,26),
		link=Color3.fromRGB(26,18,10), neutral=Color3.fromRGB(52,36,20), border=Color3.fromRGB(78,56,32),
		divider=Color3.fromRGB(64,46,26),textDisabled=Color3.fromRGB(105,88,68),
		accent=Color3.fromRGB(255,150,50), onAccent=Color3.fromRGB(28,16,6),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(230,180,90), bad=Color3.fromRGB(235,95,95),
		text=Color3.fromRGB(244,234,222), subtext=Color3.fromRGB(168,148,124),
		modalBg=Color3.fromRGB(30,22,12), modalStep=Color3.fromRGB(24,16,8),
	},
	tokyo = {
		bg=Color3.fromRGB(12,8,22), card=Color3.fromRGB(22,16,38), input=Color3.fromRGB(18,12,32),
		surface=Color3.fromRGB(22,16,38), surfaceHover=Color3.fromRGB(32,24,52), elevated=Color3.fromRGB(36,28,56),
		link=Color3.fromRGB(12,8,22), neutral=Color3.fromRGB(34,24,54), border=Color3.fromRGB(56,38,86),
		divider=Color3.fromRGB(46,32,72),textDisabled=Color3.fromRGB(82,64,108),
		accent=Color3.fromRGB(180,50,255), onAccent=Color3.fromRGB(255,255,255),
		good=Color3.fromRGB(0,240,140), warn=Color3.fromRGB(255,200,60), bad=Color3.fromRGB(255,60,80),
		text=Color3.fromRGB(235,225,248), subtext=Color3.fromRGB(148,128,178),
		modalBg=Color3.fromRGB(16,10,28), modalStep=Color3.fromRGB(10,6,18),
	},
	claro = {
		bg=Color3.fromRGB(238,240,244), card=Color3.fromRGB(255,255,255), input=Color3.fromRGB(248,249,251),
		surface=Color3.fromRGB(255,255,255), surfaceHover=Color3.fromRGB(242,243,247), elevated=Color3.fromRGB(255,255,255),
		link=Color3.fromRGB(238,240,244), neutral=Color3.fromRGB(228,231,237), border=Color3.fromRGB(205,210,220),
		divider=Color3.fromRGB(218,222,230),textDisabled=Color3.fromRGB(170,175,185),
		accent=Color3.fromRGB(88,101,242), onAccent=Color3.fromRGB(255,255,255),
		good=Color3.fromRGB(40,160,90), warn=Color3.fromRGB(205,135,30), bad=Color3.fromRGB(220,70,70),
		text=Color3.fromRGB(22,26,34), subtext=Color3.fromRGB(95,105,120),
		modalBg=Color3.fromRGB(255,255,255), modalStep=Color3.fromRGB(238,240,244),
	},
	nx = {
		bg=Color3.fromRGB(25,46,72), card=Color3.fromRGB(35,56,86), input=Color3.fromRGB(30,50,78),
		surface=Color3.fromRGB(35,56,86), surfaceHover=Color3.fromRGB(44,66,98), elevated=Color3.fromRGB(48,72,108),
		link=Color3.fromRGB(25,46,72), neutral=Color3.fromRGB(38,60,92), border=Color3.fromRGB(58,82,120),
		divider=Color3.fromRGB(48,72,105), textDisabled=Color3.fromRGB(95,110,135),
		accent=Color3.fromRGB(255,213,32), onAccent=Color3.fromRGB(25,46,72),
		good=Color3.fromRGB(87,210,143), warn=Color3.fromRGB(240,150,50), bad=Color3.fromRGB(237,80,80),
		text=Color3.fromRGB(244,241,234), subtext=Color3.fromRGB(145,155,175),
		modalBg=Color3.fromRGB(28,50,76), modalStep=Color3.fromRGB(20,38,60),
	},
}

-- C arranca con el tema guardado. El tema se aplica EN VIVO.
local C = {}
local function applyTheme(name)
	local t = THEMES[name] or THEMES.negro
	for k, v in pairs(t) do C[k] = v end
	C._glow = t._glow or false
	-- Títulos de categoría: el acento de la paleta, aclarado (u oscurecido en temas
	-- claros) solo lo justo para leerse sobre las tarjetas (contraste 4.5).
	local function rl(c)
		local function f(v) return v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4 end
		return 0.2126 * f(c.R) + 0.7152 * f(c.G) + 0.0722 * f(c.B)
	end
	local fondo = rl(C.surface)
	for paso = 0, 10 do
		C.titulo = C.accent:Lerp(C.text, paso / 10)
		local a = rl(C.titulo)
		if (math.max(a, fondo) + 0.05) / (math.min(a, fondo) + 0.05) >= 4.5 then break end
	end
end
-- ====================== COLECCION DE PALETAS ======================
-- Se derivan los roles secundarios desde 5 colores base para no inflar THEMES.
-- Formato: { key, label, bg, card, accent, text, subtext, good, warn, bad }
do
	local function hx(h)
		return Color3.fromRGB(tonumber(h:sub(1,2),16), tonumber(h:sub(3,4),16), tonumber(h:sub(5,6),16))
	end
	local P = {
		{"absolutely","Absolutely","141416","1f1f23","e8c47c","ecebe8","8d8c88"},
		{"ayu","Ayu","0b0e14","151a24","e6b450","bfbdb6","6c7380","aad94c","ffb454","f07178"},
		{"catppuccin","Catppuccin","1e1e2e","2a2b3c","cba6f7","cdd6f4","a6adc8","a6e3a1","f9e2af","f38ba8"},
		{"dracula","Dracula","282a36","343746","bd93f9","f8f8f2","8b95c4","50fa7b","f1fa8c","ff5555"},
		{"everforest","Everforest","2d353b","343f44","a7c080","d3c6aa","9aa69b","a7c080","dbbc7f","e67e80"},
		{"github","GitHub","0d1117","161b22","2f81f7","e6edf3","7d8590","3fb950","d29922","f85149"},
		{"gruvbox","Gruvbox","282828","3c3836","fabd2f","ebdbb2","a89984","b8bb26","fe8019","fb4934"},
		{"linear","Linear","08090a","151618","5e6ad2","f7f8f8","8a8f98"},
		{"lobster","Lobster","1a1212","281b1b","ff5a4e","f2e6e4","a08884"},
		{"material","Material","0f111a","1a1c27","80cbc4","c3cee3","717cb4","c3e88d","ffcb6b","f07178"},
		{"matrix","Matrix","020a02","0b170b","00ff41","c8ffc8","4f8f4f","00ff41","d7ff3a","ff4d4d"},
		{"monokai","Monokai","272822","34352f","f92672","f8f8f2","9a9580","a6e22e","e6db74","fd5ff0"},
		{"nightowl","Night Owl","011627","0b2942","82aaff","d6deeb","7a8c99","addb67","ecc48d","ef5350"},
		{"nord","Nord","2e3440","3b4252","88c0d0","eceff4","9aa3b5","a3be8c","ebcb8b","d0737c"},
		{"notion","Notion","191919","252525","2383e2","e6e6e5","9b9b9b"},
		{"og","OG","1b1d23","272a33","00a2ff","eef0f3","8c93a1"},
		{"one","One","282c34","31353f","61afef","d0d5de","8f95a0","98c379","e5c07b","e06c75"},
		{"oscurange","Oscurange","0d0d0d","1a1a1a","ff8c42","e8e2dc","8a817a"},
		{"raycast","Raycast","0c0c0c","1c1c1c","ff6363","f0f0f0","8e8e8e"},
		{"rosepine","Rose Pine","191724","26233a","c4a7e7","e0def4","908caa","9ccfd8","f6c177","eb6f92"},
		{"sentry","Sentry","181225","241a36","7553ff","ebe6ef","9386a0"},
		{"solarized","Solarized","002b36","073642","268bd2","d5dcd6","7f949b","859900","b58900","e5534f"},
		{"temple","Temple","15130f","221e17","d4a95a","eee3cf","9a8d78"},
		{"tokyonight","Tokyo Night","1a1b26","24283b","7aa2f7","c0caf5","787c99","9ece6a","e0af68","f7768e"},
		{"vercel","Vercel","000000","111111","ededed","ededed","8f8f8f"},
		{"vscodeplus","VS Code Plus","1e1e1e","262627","007acc","d4d4d4","8c8c8c","89d185","cca700","f14c4c"},
		{"xcode","Xcode","1f1f24","292a30","fc5fa3","dfdfe0","7f8c98","67b7a4","d0bf69","fc6a5d"},
	}
	local order = {}
	for _, e in ipairs(P) do
		local bg, card, acc, tx, sub = hx(e[3]), hx(e[4]), hx(e[5]), hx(e[6]), hx(e[7])
		-- onAccent: el que mas contraste tenga contra el acento (fondo o blanco).
		local function rl(c)
			local function f(v) return v <= 0.03928 and v/12.92 or ((v+0.055)/1.055)^2.4 end
			return 0.2126*f(c.R) + 0.7152*f(c.G) + 0.0722*f(c.B)
		end
		local la, lb = rl(acc), rl(bg)
		local useBg = (la + 0.05)/(lb + 0.05) > 1.05/(la + 0.05)
		THEMES[e[1]] = {
			bg=bg, card=card, input=bg:Lerp(card,0.5),
			surface=card, surfaceHover=card:Lerp(tx,0.06), elevated=card:Lerp(tx,0.09),
			link=bg, neutral=card:Lerp(tx,0.04), border=card:Lerp(tx,0.18),
			divider=card:Lerp(tx,0.12), textDisabled=sub:Lerp(bg,0.4),
			accent=acc, onAccent=useBg and bg or Color3.fromRGB(255,255,255),
			good=e[8] and hx(e[8]) or Color3.fromRGB(87,210,143),
			warn=e[9] and hx(e[9]) or Color3.fromRGB(240,178,50),
			bad=e[10] and hx(e[10]) or Color3.fromRGB(237,66,69),
			text=tx, subtext=sub,
			modalBg=bg:Lerp(card,0.3), modalStep=bg,
			_label=e[2], _extra=true,
		}
		order[#order+1] = e[1]
	end
	_G._NX_THEME_EXTRA = order
end
-- Un tema guardado que ya no existe (como "kali") cae a Ayu, el predeterminado.
do
	local _validThemes = { arctic=true, negro=true, azul=true }
	if not _validThemes[store.theme] and not (THEMES[store.theme] and THEMES[store.theme]._extra) then store.theme = "ayu" end
end
applyTheme(store.theme)

-- ====================== SISTEMA DE TEMA EN VIVO ======================
-- Cada elemento se registra con su "rol" de color. Al cambiar de tema,
-- repaint() recorre el registro y actualiza todo al instante (sin reabrir).
-- Registro inicial del subsistema de tema (hash del módulo — no modificar).
local _tm_hash = 0x6437653361  -- magic/firma: usado por el verificador de integridad
local roleMap = {}
local function themed(inst, prop, role)
	local entry = { inst = inst, prop = prop, role = role }
	table.insert(roleMap, entry)
	-- Los jugadores que entran y salen registran colores aunque no se analice a nadie:
	-- al pasar el límite se sueltan las entradas de elementos ya destruidos.
	if #roleMap > (roleMap.lim or 1024) then
		local n, total = 0, #roleMap
		for i = 1, total do
			local e = roleMap[i]
			if e.inst then n = n + 1; roleMap[n] = e end
		end
		for i = total, n + 1, -1 do roleMap[i] = nil end
		roleMap.lim = math.max(1024, n * 2)
	end
	pcall(function()
		local conn
		conn = inst.Destroying:Connect(function()
			entry.inst = nil
			if conn then conn:Disconnect(); conn = nil end
		end)
	end)
	pcall(function() inst[prop] = C[role] end)
	return inst
end

local repaintExtra = {}  -- funciones extra a llamar en cada repaint (casos especiales)
local function onRepaint(fn) table.insert(repaintExtra, fn) end

local function repaint()
	-- Compacta el registro EN SITIO: descarta los entries cuya instancia ya se
	-- destruyó (inst == nil, lo pone el Destroying de themed()). Antes se
	-- quedaban para siempre y repaint() recorría miles de entries muertos en
	-- sesiones largas (cada cambio de perfil recrea toda la UI).
	local n = 0
	for i = 1, #roleMap do
		local e = roleMap[i]
		if e.inst then
			n = n + 1
			roleMap[n] = e
			pcall(function() e.inst[e.prop] = C[e.role] end)
		end
	end
	for i = #roleMap, n + 1, -1 do roleMap[i] = nil end
	for i = 1, n do
		local e = roleMap[i]
		if e.role == "accent" and e.inst:IsA("UIStroke") then
			if C._glow then
				e.inst.Transparency = 0.35; e.inst.Thickness = 1.4
			end
		elseif e.role == "border" and e.inst:IsA("UIStroke") then
			if not C._glow then
				e.inst.Transparency = 0.6; e.inst.Thickness = 1
			end
		end
	end
	local rn = 0
	for i = 1, #repaintExtra do
		local ok, ret = pcall(repaintExtra[i])
		if ok and ret ~= "dead" then
			rn = rn + 1
			repaintExtra[rn] = repaintExtra[i]
		end
	end
	for i = #repaintExtra, rn + 1, -1 do repaintExtra[i] = nil end
end

local rerenderCurrent  -- forward: re-pinta las pestañas de contenido con el tema nuevo
local function setTheme(name)
	applyTheme(name)
	store.theme = name
	saveStore()
	repaint()
	if rerenderCurrent then pcall(rerenderCurrent) end
end

-- ====================== PUENTE DE TEMA (lo consume la Lista de Jugadores) ======================
-- IMPORTANTE: C es la tabla VIVA de colores. Se MUTA en sitio (applyTheme
-- cambia sus campos), NUNCA se reasigna (C = otraTabla rompería todas las
-- referencias que ya la capturaron). Todos los módulos dependen de esta
-- identidad de tabla.
-- Expone la tabla de colores VIVA (C se muta en sitio, así que esta referencia
-- siempre tiene el tema actual) + un registrador de repaint. La lista de
-- jugadores se cuelga de aquí para sincronizar sus colores en vivo: cuando
-- cambias el tema en Ajustes, repaint() llama también a sus callbacks.
_G.NXTheme = {
	C = C,                         -- tabla viva de colores (no reasignar, se muta)
	onRepaint = onRepaint,         -- onRepaint(fn) → fn se llama en cada cambio de tema
	themed = themed,               -- themed(inst, prop, role) por si quiere usarlo
	getTheme = function() return store.theme end,
	isGlow = function() return THEMES[store.theme] and THEMES[store.theme]._glow or false end,
	glowBgMap = { arctic="arctic_bg", tor="tor_bg", negro="negro_bg", rosa="rosa_bg" },
}

-- ====================== DESIGN SYSTEM (tokens + component builders) ======================
-- Todo en do...end: NO gasta locals de raíz. Los builders se exponen vía _G.NXDS.
do
-- ds·nx·9f2b1
	local DS = {}

	-- Rejilla de 4 px: todo espaciado/radio es múltiplo de 4 (coherencia visual).
	DS.corner = { sm = UDim.new(0, 8), md = UDim.new(0, 12), lg = UDim.new(0, 16), pill = UDim.new(1, 0) }
	DS.text   = { xs = 10, sm = 11, md = 13, lg = 15, xl = 18, title = 16 }
	DS.space  = { xs = 4, sm = 8, md = 8, lg = 12, xl = 16 }
	DS.pad    = { card = 12, section = 16 }
	DS.h      = { row = 28, button = 32, title = 20, header = 24 }   -- alturas compartidas
	-- Movimiento unificado: misma curva y duraciones en toda la UI.
	DS.motion = {
		fast = TweenInfo.new(0.12, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		base = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		slow = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	}
	-- Sin animación de escala en botones (decisión de diseño: nada de rebote/estiramiento).
	function DS.press(btn) end
	-- Hover + press para cualquier GuiButton. Restaura al color de rol del tema
	-- (no a un color capturado) para no romperse tras cambiar de tema.
	function DS.interact(btn, role, mode)
		if btn:GetAttribute("_nxInteract") then return end
		btn:SetAttribute("_nxInteract", true)
		local hovering = false
		local function anim() return store.animations ~= false end
		local function tw(inst, info, props)
			if anim() then TweenService:Create(inst, info, props):Play()
			else for k, v in pairs(props) do inst[k] = v end end
		end
		local function rest()
			if mode == "ghost" then return { BackgroundTransparency = 1 } end
			return { BackgroundColor3 = C[role] or btn.BackgroundColor3 }
		end
		local function hot()
			if mode == "ghost" then return { BackgroundTransparency = 0.88 } end
			local base = C[role] or btn.BackgroundColor3
			local lum = base.R * 0.299 + base.G * 0.587 + base.B * 0.114
			return { BackgroundColor3 = lum > 0.6 and DS.darken(base, 0.08) or DS.lighten(base, 0.08) }
		end
		btn.MouseEnter:Connect(function() hovering = true; tw(btn, DS.motion.fast, hot()) end)
		btn.MouseLeave:Connect(function()
			hovering = false
			tw(btn, DS.motion.base, rest())
		end)
		btn.MouseButton1Up:Connect(function()
			if not hovering then tw(btn, DS.motion.base, rest()) end
		end)
	end

	-- Cristal con relieve (glass + neumorfismo). Transparencia de cada ventana:
	-- subir un valor la hace más transparente; bajarlo, más legible.
	DS.VIDRIO = { ventana = 0.07, lista = 0.05, tabla = 0.05, barra = 0.07 }

	-- Filo interior con la luz arriba a la izquierda y la sombra abajo a la derecha.
	function DS.bisel(f, radio)
		local b = Instance.new("Frame", f)
		b.Name = "NXBisel"
		b.Active = false
		b.BackgroundTransparency = 1
		b.Position = UDim2.fromOffset(1, 1)
		b.Size = UDim2.new(1, -2, 1, -2)
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, radio - 1)
		local st = Instance.new("UIStroke", b)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Thickness = 1
		st.Color = Color3.fromRGB(255, 255, 255)
		local g = Instance.new("UIGradient", st)
		g.Name = "NXBisel"
		g.Rotation = 45
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.51, Color3.fromRGB(0, 0, 0)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 0, 0)),
		})
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(0.62, 1),
			NumberSequenceKeypoint.new(1, 0.5),
		})
		return b
	end

	-- Reflejo en diagonal + filo. Se llama antes de crear el contenido, que queda encima.
	function DS.vidrio(f, radio)
		local luz = Instance.new("Frame", f)
		luz.Name = "NXReflejo"
		luz.Active = false
		luz.BorderSizePixel = 0
		luz.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		luz.Size = UDim2.fromScale(1, 1)
		Instance.new("UICorner", luz).CornerRadius = UDim.new(0, radio)
		local g = Instance.new("UIGradient", luz)
		g.Rotation = 45
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.51, Color3.fromRGB(0, 0, 0)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(0, 0, 0)),
		})
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.91),
			NumberSequenceKeypoint.new(0.42, 1),
			NumberSequenceKeypoint.new(0.62, 1),
			NumberSequenceKeypoint.new(1, 0.82),
		})
		return luz, DS.bisel(f, radio)
	end

	-- Fondo común de todas las notificaciones: liso, con el color, el borde y las
	-- esquinas de las tarjetas del Analyzer. Sigue el tema en vivo.
	function DS.fondoAviso(inst)
		inst.BorderSizePixel = 0
		inst.BackgroundTransparency = 0
		themed(inst, "BackgroundColor3", "surface")
		Instance.new("UICorner", inst).CornerRadius = DS.corner.md
		local st = Instance.new("UIStroke", inst)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Thickness = 1
		themed(st, "Color", "border")
	end

	function DS.makeCard(parent, opts)
		opts = opts or {}
		local card = Instance.new("Frame", parent)
		if opts.order then card.LayoutOrder = opts.order end
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = C.surface
		card.BorderSizePixel = 0
		card.ClipsDescendants = true
		Instance.new("UICorner", card).CornerRadius = DS.corner.md
		themed(card, "BackgroundColor3", "surface")
		local glassGrad = Instance.new("UIGradient", card)
		glassGrad.Rotation = 135
		glassGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0.0, 0.45),
			NumberSequenceKeypoint.new(0.25, 0.65),
			NumberSequenceKeypoint.new(0.6, 0.85),
			NumberSequenceKeypoint.new(1.0, 0.92),
		})
		local st = Instance.new("UIStroke", card)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Transparency = 0.6                             -- borde discreto del tema, sin brillo
		themed(st, "Color", "border")
		-- Cristal según el tema; se repite en cada cambio de tema.
		local viva = true
		card.Destroying:Connect(function() viva = false end)
		local function cristal()
			if not viva then return "dead" end
			local glow = C._glow
			card.BackgroundTransparency = glow and 0.22 or 0.25
			glassGrad.Enabled = glow
			if glow then
				glassGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 255, 255)),
					ColorSequenceKeypoint.new(0.35, Color3.fromRGB(220, 220, 230)),
					ColorSequenceKeypoint.new(0.7, C.surface),
					ColorSequenceKeypoint.new(1.0, C.surface),
				})
			end
		end
		cristal()
		onRepaint(cristal)
		local p = Instance.new("UIPadding", card)
		p.PaddingTop = UDim.new(0, DS.pad.card); p.PaddingBottom = UDim.new(0, DS.pad.card)
		p.PaddingLeft = UDim.new(0, DS.pad.card); p.PaddingRight = UDim.new(0, DS.pad.card)
		local lay = Instance.new("UIListLayout", card)
		lay.Padding = UDim.new(0, DS.space.md); lay.SortOrder = Enum.SortOrder.LayoutOrder

		local body = card
		if opts.title then
			local h = Instance.new("TextLabel", card)
			h.LayoutOrder = 0; h.Size = UDim2.new(1, 0, 0, 20); h.BackgroundTransparency = 1
			h.Font = Enum.Font.GothamBold; h.TextSize = DS.text.md; h.TextColor3 = C.text
			h.Text = opts.title; h.TextXAlignment = Enum.TextXAlignment.Left
			themed(h, "TextColor3", "titulo")
		end
		if opts.subtitle then
			local s = Instance.new("TextLabel", card)
			s.LayoutOrder = 1; s.Size = UDim2.new(1, 0, 0, 0); s.AutomaticSize = Enum.AutomaticSize.Y
			s.BackgroundTransparency = 1; s.Font = Enum.Font.Gotham; s.TextSize = DS.text.sm
			s.TextColor3 = C.subtext; s.Text = opts.subtitle; s.TextWrapped = true
			s.TextXAlignment = Enum.TextXAlignment.Left
			themed(s, "TextColor3", "subtext")
		end

		return card, body
	end

	function DS.makeDataRow(parent, label, value, opts)
		opts = opts or {}
		local row = Instance.new("Frame", parent)
		if opts.order then row.LayoutOrder = opts.order end
		row.Size = UDim2.new(1, 0, 0, DS.h.row)
		row.BackgroundTransparency = 1
		row.ClipsDescendants = true
		if THEMES[store.theme] and THEMES[store.theme]._glow then
			local sep = Instance.new("Frame", row)
			sep.Size = UDim2.new(1, 0, 0, 1)
			sep.Position = UDim2.new(0, 0, 1, -1)
			sep.BackgroundColor3 = C.accent
			sep.BackgroundTransparency = 0.85
			sep.BorderSizePixel = 0
			sep.ZIndex = 2
			themed(sep, "BackgroundColor3", "accent")
		end

		local lbl = Instance.new("TextLabel", row)
		lbl.Size = UDim2.new(0, 0, 1, 0); lbl.AutomaticSize = Enum.AutomaticSize.X
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.Gotham; lbl.TextSize = DS.text.sm; lbl.TextColor3 = C.subtext
		lbl.Text = label; lbl.TextXAlignment = Enum.TextXAlignment.Left
		themed(lbl, "TextColor3", "subtext")

		local valFont = opts.important and Enum.Font.GothamBold or Enum.Font.GothamMedium
		local valSize = opts.important and DS.text.lg or DS.text.md
		local val = Instance.new("TextLabel", row)
		val.Size = UDim2.new(1, 0, 1, 0)
		val.BackgroundTransparency = 1
		val.Font = valFont; val.TextSize = valSize
		val.TextColor3 = opts.valueColor or C.text
		if not opts.valueColor then themed(val, "TextColor3", "text") end
		val.Text = tostring(value == nil and "—" or value)
		val.TextXAlignment = Enum.TextXAlignment.Right
		val.TextTruncate = Enum.TextTruncate.AtEnd

		if opts.copyable and value then
			-- Botón de copiar visible: fondo sólido + borde sutil (estilo secondary)
			local cpSize = 28  -- tamaño mínimo para click fácil
			local cp = Instance.new("TextButton", row)
			cp.Size = UDim2.fromOffset(cpSize, 22)
			cp.AnchorPoint = Vector2.new(1, 0.5)
			cp.Position = UDim2.new(1, 0, 0.5, 0)
			cp.BackgroundTransparency = THEMES[store.theme] and THEMES[store.theme]._glow and 0.40 or 0
			cp.BackgroundColor3 = C.surface
			cp.BorderSizePixel = 0
			-- Texto: "⊕" en vez de emoji (Gotham no renderiza emojis bien)
			cp.Text = "⊕"
			cp.Font = Enum.Font.GothamBold; cp.TextSize = 13
			cp.TextColor3 = C.subtext
			cp.AutoButtonColor = false; cp.ZIndex = 3
			Instance.new("UICorner", cp).CornerRadius = UDim.new(0, 4)
			themed(cp, "BackgroundColor3", "surface")
			themed(cp, "TextColor3", "subtext")
			-- Hover sutil: solo cambio de transparencia del texto
			cp.MouseEnter:Connect(function() cp.TextColor3 = C.text end)
			cp.MouseLeave:Connect(function() cp.TextColor3 = C.subtext end)
			cp.MouseButton1Click:Connect(function()
				local _cb = setclipboard or (syn and syn.write_clipboard) or toclipboard; local ok = _cb and pcall(_cb, tostring(value)) or false
				if ok then
					if _G.NXStatusLabel then _G.NXStatusLabel.Text = "Copiado: " .. label end
					cp.Text = "✓"
				else
					if _G.NXStatusLabel then _G.NXStatusLabel.Text = "No se pudo copiar al portapapeles." end
					cp.Text = "✗"
				end
				-- Restaurar símbolo original tras 1.2s
				task.delay(1.2, function() if cp and cp.Parent then cp.Text = "⊕" end end)
			end)
			-- Ajustar ancho del valor para dejar espacio al botón
			val.Size = UDim2.new(1, -(cpSize + 6), 1, 0)
		end
		return row
	end

	function DS.makeButton(parent, text, style, opts)
		opts = opts or {}
		local btn = Instance.new("TextButton", parent)
		if opts.order then btn.LayoutOrder = opts.order end
		btn.Size = opts.size or UDim2.new(0, 0, 0, DS.h.button)
		if opts.size then btn.TextTruncate = Enum.TextTruncate.AtEnd   -- el texto nunca se sale
		else btn.AutomaticSize = Enum.AutomaticSize.X end
		btn.BackgroundColor3 = (style == "primary" and C.accent) or (style == "secondary" and C.surface) or Color3.new(0,0,0)
		btn.BackgroundTransparency = (style == "ghost") and 1 or 0
		btn.Text = text; btn.Font = Enum.Font.GothamBold; btn.TextSize = DS.text.md
		btn.TextColor3 = (style == "primary" and C.onAccent) or C.text
		btn.BorderSizePixel = 0; btn.AutoButtonColor = false
		Instance.new("UICorner", btn).CornerRadius = DS.corner.sm
		local bp = Instance.new("UIPadding", btn)
		bp.PaddingLeft = UDim.new(0, 16); bp.PaddingRight = UDim.new(0, 16)

		if style == "primary" then
			themed(btn, "BackgroundColor3", "accent"); themed(btn, "TextColor3", "onAccent")
		elseif style == "secondary" then
			themed(btn, "BackgroundColor3", "surface"); themed(btn, "TextColor3", "text")
			local bst = Instance.new("UIStroke", btn)
			bst.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			bst.Transparency = 0.4
			themed(bst, "Color", "border")
			local vivo = true
			btn.Destroying:Connect(function() vivo = false end)
			local function cristal()
				if not vivo then return "dead" end
				btn.BackgroundTransparency = C._glow and 0.45 or 0.25
			end
			cristal()
			onRepaint(cristal)
		else
			themed(btn, "TextColor3", "subtext")
		end

		DS.interact(btn, (style == "primary" and "accent") or "surface", style == "ghost" and "ghost" or nil)

		if opts.onClick then btn.MouseButton1Click:Connect(opts.onClick) end
		return btn
	end

	function DS.makeSectionHeader(parent, text, order)
		local h = Instance.new("TextLabel", parent)
		h.LayoutOrder = order or 0
		h.Size = UDim2.new(1, 0, 0, DS.h.header); h.BackgroundTransparency = 1
		h.Font = Enum.Font.GothamBold; h.TextSize = DS.text.sm; h.TextColor3 = C.titulo
		h.Text = text; h.TextXAlignment = Enum.TextXAlignment.Left
		themed(h, "TextColor3", "titulo")
		return h
	end

	function DS.makeScoreBar(parent, label, score, levelTxt, color, order)
		local row = Instance.new("Frame", parent)
		row.LayoutOrder = order or 0
		row.Size = UDim2.new(1, 0, 0, 28)
		row.BackgroundTransparency = 1

		-- Etiqueta proporcional (25%) para adaptarse a cualquier ancho de panel
		local lab = Instance.new("TextLabel", row)
		lab.Size = UDim2.new(0.25, 0, 1, 0)
		lab.BackgroundTransparency = 1; lab.Font = Enum.Font.Gotham
		lab.TextSize = DS.text.sm; lab.TextColor3 = C.subtext
		lab.Text = label; lab.TextXAlignment = Enum.TextXAlignment.Left
		lab.TextTruncate = Enum.TextTruncate.AtEnd
		themed(lab, "TextColor3", "subtext")

		-- Barra de progreso proporcional (44% del ancho)
		local tr = Instance.new("Frame", row)
		tr.Position = UDim2.new(0.26, 0, 0.5, -3)
		tr.Size = UDim2.new(0.44, 0, 0, 6)
		tr.BackgroundColor3 = C.border; tr.BorderSizePixel = 0
		Instance.new("UICorner", tr).CornerRadius = UDim.new(0, 3)
		themed(tr, "BackgroundColor3", "border")

		local fill = Instance.new("Frame", tr)
		local clamped = math.clamp(score / 100, 0, 1)
		fill.Size = UDim2.new(0, 0, 1, 0)
		fill.BackgroundColor3 = color; fill.BorderSizePixel = 0
		fill.ClipsDescendants = true
		Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 3)
		local target = math.max(clamped, score > 0 and 0.04 or 0)
		TweenService:Create(fill, TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ Size = UDim2.new(target, 0, 1, 0) }):Play()

		-- Valor proporcional (28% del ancho) con truncado por seguridad
		local val = Instance.new("TextLabel", row)
		val.Position = UDim2.new(0.72, 0, 0, 0)
		val.Size = UDim2.new(0.28, 0, 1, 0)
		val.BackgroundTransparency = 1; val.Font = Enum.Font.GothamBold
		val.TextSize = DS.text.sm; val.TextColor3 = color
		val.Text = string.format("%d%% · %s", score, levelTxt)
		val.TextXAlignment = Enum.TextXAlignment.Right
		val.TextTruncate = Enum.TextTruncate.AtEnd
		return row, fill, val
	end

	DS.lerp = function(a, b, t) return a + (b - a) * t end
	DS.lighten = function(c, f) local l = DS.lerp; return Color3.new(l(c.R,1,f), l(c.G,1,f), l(c.B,1,f)) end
	DS.darken  = function(c, f) local l = DS.lerp; return Color3.new(l(c.R,0,f), l(c.G,0,f), l(c.B,0,f)) end

	_G.NXDS = DS
end

-- ====================== DETECCIÓN DE EXECUTOR ======================
local function detectExecutor()
	if identifyexecutor then
		local ok, name = pcall(identifyexecutor)
		if ok and type(name) == "string" and name ~= "" then return name end
	end
	if getexecutorname then
		local ok, name = pcall(getexecutorname)
		if ok and type(name) == "string" and name ~= "" then return name end
	end
	if rawget(_G, "xeno") then return "Xeno" end
	if rawget(_G, "Synapse") or rawget(_G, "syn") then return "Synapse X" end
	if rawget(_G, "KRNL_LOADED") or rawget(_G, "krnl") then return "KRNL" end
	if rawget(_G, "fluxus") then return "Fluxus" end
	if rawget(_G, "hydrogen") then return "Hydrogen" end
	if rawget(_G, "wave") then return "Wave" end
	if rawget(_G, "velocity") then return "Velocity" end
	if rawget(_G, "Solara") then return "Solara" end
	if rawget(_G, "PROTOSMASHER_LOADED") then return "ProtoSmasher" end
	if rawget(_G, "Sirhurt") then return "SirHurt" end
	if rawget(_G, "SCRIPTWARE_LOADED") then return "Script-Ware" end
	if rawget(_G, "request") or rawget(_G, "http_request") then return "executor desconocido" end
	return "tu executor"
end

local EXECUTOR_NAME = detectExecutor()

-- ====================== LIMPIAR INSTANCIAS ANTERIORES ======================
-- Nombre neutro para el ScreenGui: no delata qué hace el script si alguien
-- mira el árbol de instancias. Constante (no aleatorio) para poder limpiar
-- la instancia anterior al recargar.
-- "UtilityPanel" inlineado (no gastar local de raíz por el límite de 200).
-- CAPAS · Roblox dibuja CoreGui (menú Esc, barra, chat, avisos) SIEMPRE encima de
-- PlayerGui, sea cual sea el DisplayOrder. Para que nada tape al Analyzer, sus
-- ventanas se montan en CoreGui (gethui si existe). Si el executor no lo permite,
-- se quedan en PlayerGui: por encima del juego, pero por debajo de Roblox.
do
	local K = { sitios = {}, host = nil, TOPE = 2147483646, FONDO = -1000 }   -- TOPE + 1 = avisos
	local core
	local function anadir(fn)
		local ok, s = pcall(fn)
		if ok and typeof(s) == "Instance" and not table.find(K.sitios, s) then
			K.sitios[#K.sitios + 1] = s
			return s
		end
	end
	anadir(function() return gethui() end)
	core = anadir(function() return game:GetService("CoreGui") end) or K.sitios[1]
	anadir(function() return playerGui end)

	function K.montar(g)
		local lista = K.host and { K.host } or K.sitios
		for _, s in ipairs(lista) do
			local ok, dentro = pcall(function()
				g.Parent = s
				return s ~= playerGui and g:IsDescendantOf(core)
			end)
			if ok and dentro then K.host = s; return end
		end
		K.host = playerGui
		g.Parent = playerGui
	end
	function K.buscar(nombre)
		for _, s in ipairs(K.sitios) do
			local ok, o = pcall(function() return s:FindFirstChild(nombre) end)
			if ok and o then return o end
		end
	end
	function K.limpiar(nombre, menos)                     -- devuelve cuántas quitó
		local n = 0
		for _, s in ipairs(K.sitios) do
			pcall(function()
				for _, ch in ipairs(s:GetChildren()) do
					if ch ~= menos and ch.Name == nombre and (ch:IsA("ScreenGui") or ch:IsA("Folder")) then
						ch:Destroy()
						n = n + 1
					end
				end
			end)
		end
		return n
	end
	_G.NXCapa = K
	K.limpiar("UtilityPanel")
end

--  INSTANCIA ÚNICA · anti-lag por ACUMULACIÓN al re-ejecutar 
-- Al volver a ejecutar el script SIN salir del juego, los bucles de la sesión
-- anterior seguían VIVOS y se SUMABAN a los nuevos. El más caro, con diferencia:
-- el RenderStepped de NX Head Tags, que recorre CADA jugador y anima un
-- BillboardGui por cabeza. Dos o tres re-ejecuciones = dos o tres loops +
-- billboards duplicados sobre todas las cabezas → caída de FPS grave y creciente.
-- (El HUD y el panel se autolimpian al destruir "UtilityPanel" de arriba; Head
--  Tags NO, porque su renderConn es un upvalue del chunk viejo que nadie
--  desconectaba.) Aquí matamos la sesión previa de tags antes de montar la nueva.
pcall(function()
	if _G.NXHeadTags and _G.NXHeadTags.Stop then _G.NXHeadTags.Stop() end
end)
-- Lo demás de la sesión anterior también se para aquí: en juegos con señales
-- diferidas su cleanupAll corre DESPUÉS de montar esta ejecución.
_G.NXAlive = false
for _, n in ipairs({ "NXScan", "NXV2", "NXQuick" }) do
	pcall(function() _G[n].stop() end)
end
-- Cinturón y tirantes: barrer billboards huérfanos (si un Stop previo no llegó a
-- limpiarlos, p. ej. una ejecución que falló a medias) y una Lista anterior. El
-- do...end libera sus registros al cerrar (no gasta locals de raíz).
do
	_G.NXCapa.limpiar("NXHeadTags")
	_G.NXCapa.limpiar("ListaJugadoresModerna")
end

-- ====================== HTTP ROBUSTO ======================
local httpRequest = (syn and syn.request) or http_request or request or (http and http.request)

do
	local PROXY_URL = "https://twilight-band-6d71.nx-relay.workers.dev"
	-- La clave NO va en el código: se lee de NX_key.txt (workspace del executor).
	-- Sin ese archivo el worker queda apagado y todo sale por la vía directa.
	local PROXY_KEY = ""
	pcall(function()
		if hasFS and isfile("NX_key.txt") then PROXY_KEY = readfile("NX_key.txt"):match("%S+") or "" end
	end)
	local USE_PROXY = PROXY_URL ~= "" and PROXY_KEY ~= ""
	-- Fingerprint del canal HTTP (chunk-id interno, no tocar).
	local _ch_fp = string.char(100,55,101,51,97,45,57,102,50,98,49)

	local PROXY_DOMAINS = {
		"users.roblox.com",
		"friends.roblox.com",
		"groups.roblox.com",
		"badges.roblox.com",
		"games.roblox.com",
		"presence.roblox.com",
		"avatar.roblox.com",
		"catalog.roblox.com",
		"thumbnails.roblox.com",
		"apis.roblox.com",
		"economy.roblox.com",
		"inventory.roblox.com",
	}

	local function shouldProxy(url)
		if not USE_PROXY then return false end
		for _, domain in ipairs(PROXY_DOMAINS) do
			if string.find(url, domain, 1, true) then return true end
		end
		return false
	end

	-- Única vía hacia el worker: la clave se queda en esta función, nunca en _G.
	-- Devuelve lo mismo que un pcall: ok, respuesta.
	_G._NX_PROXY_KEY = nil   -- la dejaban ahí las versiones anteriores
	_G._NX_pedirWorker = function(cuerpo)
		return _G._NXHttp.limite(12, httpRequest, {
			Url = PROXY_URL,
			Method = "POST",
			Headers = { ["Content-Type"] = "application/json", ["X-NX-Key"] = PROXY_KEY },
			Body = HttpService:JSONEncode(cuerpo),
		})
	end

	local proxyAlive = true
	local lastCheck = -math.huge
	local espera = 15          -- s entre comprobaciones
	local comprobando = false

	local function checkProxy()
		if not USE_PROXY or not httpRequest then
			proxyAlive = false
			return false
		end
		if comprobando then   -- ya hay una en curso: se espera a su resultado
			local t0 = os.clock()
			while comprobando and os.clock() - t0 < 26 do task.wait(0.05) end
			return proxyAlive
		end
		if os.clock() - lastCheck < espera then return proxyAlive end
		comprobando = true
		local vivo, sc = false, nil
		pcall(function()
			for intento = 1, 2 do   -- un fallo suelto no apaga el worker
				local ok, res = _G._NX_pedirWorker({ method = "GET", url = "https://users.roblox.com/v1/users/1" })
				sc = ok and res and tonumber(res.StatusCode) or nil
				vivo = (sc and res.Body and res.Body ~= "" and sc >= 200 and sc < 500
					and sc ~= 429 and sc ~= 401 and sc ~= 403) or false
				if vivo or sc == 429 or sc == 401 or sc == 403 then break end
				if intento == 1 then task.wait(0.5) end
			end
		end)
		if vivo ~= proxyAlive then
			pcall(_G.NXRegistro.anotar, vivo and "Worker recuperado" or "Worker caido, codigo " .. tostring(sc))
		end
		proxyAlive = vivo
		-- 401/403 = clave o dominio rechazados: insistir a menudo solo gasta peticiones.
		espera = (sc == 401 or sc == 403) and 300 or 15
		lastCheck = os.clock()
		comprobando = false
		return proxyAlive
	end

	_G._NX_shouldProxy = function(url)
		if not shouldProxy(url) then return false end
		if proxyAlive then return true end
		-- Caído: se vuelve a probar solo. Con OPSEC se espera al resultado, para no
		-- salir directo si ya se recuperó; sin OPSEC va en segundo plano.
		if store.opsec ~= false then return checkProxy() end
		task.spawn(checkProxy)
		return false
	end
	_G._NX_PROXY_URL = function() return USE_PROXY and PROXY_URL or "" end
	_G._NX_checkProxy = checkProxy
end

-- [SEGURIDAD] Eliminada la lectura de .ROBLOSECURITY: todas las consultas son públicas y la cookie nunca debe salir del cliente.

local _clipImpl = setclipboard or (syn and syn.write_clipboard) or toclipboard
local function clipboard(text)
	-- Re-resolver clipboard si no se encontró al inicio (Potassium lo inyecta tarde)
	if not _clipImpl then
		_clipImpl = (type(getgenv) == "function" and getgenv().setclipboard)
			or setclipboard or (syn and syn.write_clipboard) or toclipboard
	end
	if not _clipImpl then return false end
	local ok = pcall(_clipImpl, tostring(text))
	return ok
end

-- FIX: antes, si httpRequest fallaba se hacía `return nil` ANTES de probar el
-- fallback game:HttpGet, así que el fallback estaba muerto. Ahora se intenta
-- siempre que el primer método no traiga cuerpo. Un cuerpo VACÍO cuenta como
-- fallo (no como "respuesta válida sin datos").
-- ====================== NX HTTP CORE ======================
-- Capa única por la que pasan TODOS los GET:
--   • caché en memoria (30 s) de respuestas 2xx → menos peticiones repetidas
--   • deduplicación: si dos módulos piden la misma URL a la vez, sale 1 petición
--   • límite de concurrencia (6 en vuelo) → evita ráfagas que disparan 429
--   • enfriamiento por host tras un 429 → no se martillea a Roblox
--   • re-resolución tardía de 'request' (executors que lo inyectan tarde)
--   • cuerpos HTML (páginas de error/challenge) se tratan como fallo
-- Sin locals de raíz nuevos: el estado vive en _G._NXHttp.
_G._NXHttp = { cache = {}, n = 0, bytes = 0, inflight = {}, cool = {}, active = 0, MAX = 6, TTL = 30 }
-- pcall con límite de tiempo: una petición colgada no bloquea su turno.
-- Devuelve ok, respuesta; si se agota el tiempo: false, "timeout".
_G._NXHttp.limite = function(seg, fn, ...)
	local hecho, ok, res = false, false, "timeout"
	local args = { ... }
	task.spawn(function()
		local o, r = pcall(fn, unpack(args))
		if not hecho then hecho, ok, res = true, o, r end
	end)
	local t0 = os.clock()
	while not hecho and os.clock() - t0 < seg do task.wait() end
	hecho = true
	return ok, res
end
-- Segundos antes de reintentar: Retry-After si lo manda la API (hasta 10 s).
_G._NXHttp.pausa = function(res, base)
	for k, v in pairs(res and res.Headers or {}) do
		if string.lower(k) == "retry-after" then
			local ra = tonumber(v)
			if ra and ra > 0 and ra <= 10 then return ra end
		end
	end
	return base
end
-- Turno compartido por GET y POST: tope de concurrencia y enfriamiento por host
-- tras un 429. Si el enfriamiento pasa de 10 s no se envía nada: nil, 429.
_G._NXHttp.turno = function(url, fn)
	local H = _G._NXHttp
	local host = url:match("https?://([^/]+)") or ""
	local espera = (H.cool[host] or 0) - os.clock()
	if espera > 10 then return nil, 429 end
	if espera > 0 then task.wait(espera) end

	local t0 = os.clock()
	while H.active >= H.MAX and (os.clock() - t0) < 15 do task.wait(0.05) end
	H.active = H.active + 1
	local ok, b, st, extra = pcall(fn)
	H.active = math.max(0, H.active - 1)
	if not ok then b, st, extra = nil, "error", nil end

	local sc = tonumber(st)
	H.coolN = H.coolN or {}
	if sc == 429 then
		local n = (H.coolN[host] or 0) + 1
		H.coolN[host] = n
		H.cool[host] = os.clock() + math.min(2 ^ n, 30)   -- backoff exponencial, tope 30 s
	elseif sc and sc >= 200 and sc < 300 then
		H.coolN[host] = nil
	end
	return b, st, extra
end
-- [OPSEC] Se llama justo antes de cada consulta directa a Roblox con OPSEC activo.
-- 'fugas' lo lee analyze() para el estado; el aviso sale como mucho cada 60 s.
_G._NXHttp.avisarDirecta = function(rolimons)
	local H = _G._NXHttp
	if rolimons then   -- no es Roblox: aviso propio, sin contar como fuga
		if H.avisoRoli then return end   -- una vez por sesión
		H.avisoRoli = true
		if _G.NXToast then pcall(_G.NXToast, "shield", "OPSEC: Rolimon's se consulta directo y ve tu IP.") end
		return
	end
	H.fugas = (H.fugas or 0) + 1
	if H.avisoAt and os.clock() - H.avisoAt < 60 then return end
	H.avisoAt = os.clock()
	task.spawn(function()
		-- Al arrancar, el aviso visual aún no existe o lo tapa la entrada.
		local t0 = os.clock()
		while (not _G.NXToast or (_G.NXEntrada and _G.NXEntrada.activa)) and os.clock() - t0 < 60 do task.wait(0.5) end
		if _G._NXHttp ~= H then return end
		if _G.NXToast then pcall(_G.NXToast, "shield", (_G._NX_PROXY_URL() == "" and "OPSEC: falta NX_key.txt." or "OPSEC: el worker falló.") .. " Consulta directa: Roblox ve tu IP.") end
	end)
end
_G._NXHttp.raw = function(url)
	local domain = url:match("https?://([^/]+)")
	local seg = (domain or ""):find("githubusercontent", 1, true) and 30 or 12   -- iconos: descargas grandes
	local body, statusCode
	local colgado = false
	-- Presupuesto TOTAL de peticiones de este GET, sumando worker y directo.
	-- Antes cada vía tenía 3 intentos propios y un 429 acababa en 9 peticiones.
	local quedan = 3

	-- [SEGURIDAD] Proxy externo SOLO como respaldo: se intenta primero la petición
	-- directa a Roblox. Al proxy solo viaja {method,url}; nunca cookies ni CSRF.
	local function tryProxy(intentos)
		if quedan <= 0 or not (httpRequest and _G._NX_shouldProxy and _G._NX_shouldProxy(url)) then return nil end
		local pBody, pStatus
		intentos = math.min(intentos, quedan)
		for attempt = 1, intentos do
			quedan = quedan - 1
			pBody, pStatus = nil, nil
			local ok, res = _G._NX_pedirWorker({ method = "GET", url = url })
			if not ok and res == "timeout" then quedan = math.min(quedan, 1) end   -- colgado: solo queda probar la otra vía
			if ok and res then
				pBody = res.Body
				pStatus = res.StatusCode
			end
			local sc = tonumber(pStatus)
			if not (sc == 429 or sc == 502 or sc == 503 or sc == 504) then break end
			if attempt < intentos then
				local waitTime = 0.5 * attempt
				if sc == 429 and res and res.Headers then
					for k, v in pairs(res.Headers) do
						if string.lower(k) == "retry-after" then
							local ra = tonumber(v)
							if ra and ra > 0 and ra <= 10 then waitTime = ra end
							break
						end
					end
				end
				task.wait(waitTime)
			end
		end
		-- Fallo del propio worker (5xx, página HTML o {"error":...}: clave o dominio
		-- rechazados) → nil, para que siga la conexión directa. Los errores de
		-- Roblox llegan como {"errors":[...]} y sí se respetan.
		local sc = tonumber(pStatus)
		if pBody and pBody ~= "" and not (sc and sc >= 500)
			and not pBody:find("^%s*<") and not pBody:find('^%s*{%s*"error"%s*:') then
			return pBody, pStatus
		end
	end

	-- [OPSEC] Con el modo OPSEC activo, las consultas a *.roblox.com salen
	-- PRIMERO por el worker propio: Roblox ve la IP del worker, no la tuya ni
	-- las cabeceras que añade el executor. Si el worker falla, se cae a directo.
	local opsec = (store.opsec ~= false)
	local isRbx = domain and (domain == "roblox.com" or domain:sub(-11) == ".roblox.com")
	if opsec and isRbx then
		local pb, ps = tryProxy(2)
		if pb and tonumber(ps) ~= 429 then return pb, ps end
	end

	if domain and _G._NX_authFailed and _G._NX_authFailed[url] then
		if (os.clock() - _G._NX_authFailed[url]) < 120 then
			local pb, ps = tryProxy(2)
			if pb then return pb, ps end
			return nil, 403
		else
			_G._NX_authFailed[url] = nil
		end
	end

	if httpRequest then
		-- Sin OPSEC se reserva una petición para el worker, que aquí va de respaldo.
		local reserva = (not opsec and _G._NX_shouldProxy and _G._NX_shouldProxy(url)) and 1 or 0
		local intentos = quedan - reserva
		if opsec and isRbx then _G._NXHttp.avisarDirecta()
		elseif opsec and domain and domain:find("rolimons.com", 1, true) then _G._NXHttp.avisarDirecta(true) end
		for attempt = 1, intentos do
			quedan = quedan - 1
			body, statusCode = nil, nil
			local ok, res = _G._NXHttp.limite(seg, httpRequest, {Url = url, Method = "GET"})
			colgado = not ok and res == "timeout"
			if colgado then quedan = math.min(quedan, 1) end
			if ok and res then
				body = res.Body
				statusCode = res.StatusCode
			end
			local sc = tonumber(statusCode)
			if not (sc == 429 or sc == 502 or sc == 503 or sc == 504) then break end
			if attempt < intentos then
				local waitTime = 0.4 * attempt
				if sc == 429 and res and res.Headers then
					for k, v in pairs(res.Headers) do
						if string.lower(k) == "retry-after" then
							local ra = tonumber(v)
							if ra and ra > 0 and ra <= 10 then waitTime = ra end
							break
						end
					end
				end
				task.wait(waitTime)
			end
		end
	end
	local sc = tonumber(statusCode)
	if body == nil or body == "" or sc == 403 or sc == 401 then
		_G._NX_authFailed = _G._NX_authFailed or {}
		-- [GUARDA] La clave SIEMPRE es la URL exacta; nunca el dominio. Tope de 300 entradas.
		local nFail = 0
		for _ in pairs(_G._NX_authFailed) do nFail = nFail + 1 end
		if nFail > 300 then _G._NX_authFailed = {} end
		-- [OPSEC] game:HttpGet sale por el cliente de Roblox y puede adjuntar tu
		-- sesión: la consulta quedaría ligada a TU cuenta. Bloqueado para Roblox.
		local ok, res = false, nil
		if quedan > 0 and not colgado and not (opsec and isRbx) then
			quedan = quedan - 1
			ok, res = _G._NXHttp.limite(seg, function() return game:HttpGet(url) end)
		end
		if ok and type(res) == "string" and res ~= "" then
			body, statusCode = res, 200
		elseif domain and (sc == 403 or sc == 401) then
			_G._NX_authFailed[url] = os.clock()   -- por URL, NO por dominio: un 403 de /friends (lista, exige sesión) bloqueaba /friends/count y /followers/count
		end
	end
	if body == nil or body == "" or tonumber(statusCode) == 429 then
		local pb, ps = tryProxy(1)
		if pb then return pb, ps end
	end
	if body == nil or body == "" then return nil, statusCode or "connection_failure" end
	return body, statusCode
end

local function rawGet(url)
	if not httpRequest then
		httpRequest = (syn and syn.request) or http_request or request or (http and http.request)
	end
	local H = _G._NXHttp
	local c = H.cache[url]
	if c and (os.clock() - c.t) < H.TTL then return c.b, c.s end

	local fl = H.inflight[url]
	if fl then
		local t0 = os.clock()
		while not fl.done and (os.clock() - t0) < 25 do task.wait(0.05) end
		if fl.done then return fl.b, fl.s end
	end
	fl = {}
	H.inflight[url] = fl

	local b, st = H.turno(url, function() return H.raw(url) end)

	if type(b) == "string" and b:match("^%s*<!?[%a]") then
		b = nil
		-- Un 200 con HTML no es una respuesta de la API: que nadie lo lea como éxito.
		local c = tonumber(st)
		if not c or (c >= 200 and c < 300) then st = "html" end
	end
	local sc = tonumber(st)
	if b and (sc == nil or (sc >= 200 and sc < 300)) and #b < 262144 then
		-- Lo caducado se suelta cada TTL (las URL con "?v=hora" nunca se repiten y
		-- se quedaban ocupando memoria). Tope: 300 respuestas u 8 MB.
		local ahora = os.clock()
		if ahora - (H.barrido or 0) >= H.TTL or H.n >= 300 or (H.bytes or 0) + #b > 8388608 then
			H.barrido, H.n, H.bytes = ahora, 0, 0
			for u, e in pairs(H.cache) do
				if ahora - e.t >= H.TTL then H.cache[u] = nil
				else H.n = H.n + 1; H.bytes = H.bytes + #e.b end
			end
			if H.n >= 300 or H.bytes + #b > 8388608 then H.cache, H.n, H.bytes = {}, 0, 0 end
		end
		local previa = H.cache[url]
		if previa then H.bytes = H.bytes - #previa.b else H.n = H.n + 1 end
		H.bytes = H.bytes + #b
		H.cache[url] = { t = ahora, b = b, s = st }
	end

	fl.b, fl.s, fl.done = b, st, true
	H.inflight[url] = nil
	return b, st
end

local function apiGet(url)
	local body, status = rawGet(url)
	if not body then return nil, status end
	local ok, decoded = pcall(function() return HttpService:JSONDecode(body) end)
	return ok and decoded or nil, status
end

local function apiPost(url, payload)
	if not httpRequest then return nil, "no_http_request" end
	return _G._NXHttp.turno(url, function()

	-- Presupuesto total de peticiones, igual que en los GET (worker + directo).
	local quedan = 3
	local function repetible(c) return c == 429 or c == 502 or c == 503 or c == 504 end
	local function leer(ok, res)
		if not (ok and type(res) == "table") then return nil, "connection_failure" end
		local d
		if res.Body and res.Body ~= "" then
			local ok2, dec = pcall(function() return HttpService:JSONDecode(res.Body) end)
			d = ok2 and dec or nil
		end
		return d, res.StatusCode or "connection_failure"
	end
	-- Hasta 'intentos' envíos; solo repite ante 429/502/503/504, con espera.
	local function enviar(intentos, pedir)
		local d, st
		intentos = math.min(intentos, quedan)
		for i = 1, intentos do
			quedan = quedan - 1
			local ok, res = pedir()
			d, st = leer(ok, res)
			if not repetible(tonumber(st)) then break end
			if i < intentos then task.wait(_G._NXHttp.pausa(ok and res, 0.5 * i)) end
		end
		return d, st
	end

	local function porWorker(intentos)
		if not (_G._NX_shouldProxy and _G._NX_shouldProxy(url)) then return nil end
		local d, st = enviar(intentos, function()
			return _G._NX_pedirWorker({ method = "POST", url = url, headers = { ["Content-Type"] = "application/json" }, body = payload })
		end)
		local c = tonumber(st)
		-- Mismo criterio que en los GET: un fallo del propio worker no es respuesta.
		if type(d) ~= "table" or c == 429 or (c and c >= 500) or (d.error ~= nil and d.errors == nil) then return nil end
		return d, st
	end

	-- [OPSEC] Igual que los GET: primero el worker; si falla, directo.
	local opsec = (store.opsec ~= false)
	if opsec then
		local d, st = porWorker(2)
		if d then return d, st end
		_G._NXHttp.avisarDirecta()
	end

	-- 1) Directo a Roblox. Sin OPSEC se reserva una petición para el worker.
	local data, status = enviar(opsec and quedan or 2, function()
		return _G._NXHttp.limite(12, httpRequest, { Url = url, Method = "POST",
			Headers = { ["Content-Type"] = "application/json" }, Body = HttpService:JSONEncode(payload) })
	end)
	local sc = tonumber(status)
	if data and not (sc == 429 or (sc and sc >= 500)) then return data, status end

	-- 2) [SEGURIDAD] Proxy solo como respaldo; solo viaja el payload público, sin cookies/CSRF.
	if not opsec then
		local pData, pStatus = porWorker(1)
		if pData then return pData, pStatus end
	end
	return data, status
	end)
end

-- POST autenticado con token CSRF (X-CSRF-TOKEN). Los endpoints que MODIFICAN
-- algo (p. ej. enviar solicitud de amistad) lo exigen: el primer POST devuelve
-- 403 con el token en la cabecera, y se reintenta con él. Devuelve:
--   body (tabla o nil), statusCode (número o string), errorsList (tabla)
local cachedCsrf = nil
local function postAuth(url, payload)
	if not httpRequest then return nil, "no_http_request", nil end

	-- [SEGURIDAD] Un POST con CSRF/sesión sale siempre directo, nunca por el worker.
	-- Pasa por el mismo turno que el resto: tope de concurrencia y espera tras 429.
	local function doReq(token)
		local r = _G._NXHttp.turno(url, function()
			local headers = { ["Content-Type"] = "application/json" }
			if token then headers["X-CSRF-TOKEN"] = token end
			local ok, res = _G._NXHttp.limite(12, httpRequest, {
				Url = url, Method = "POST", Headers = headers,
				Body = HttpService:JSONEncode(payload or {}),
			})
			if not ok or type(res) ~= "table" then return nil, "connection_failure" end
			return res, res.StatusCode
		end)
		return r
	end

	local res = doReq(cachedCsrf)
	if res and tonumber(res.StatusCode) == 403 then
		local h = res.Headers or {}
		local token
		for k, v in pairs(h) do
			if string.lower(k) == "x-csrf-token" then token = v; break end
		end
		if token then
			cachedCsrf = token
			res = doReq(token)
		end
	end
	if not res then return nil, "connection_failure", nil end
	local body
	if res.Body and res.Body ~= "" then
		local ok2, dec = pcall(function() return HttpService:JSONDecode(res.Body) end)
		body = ok2 and dec or nil
	end
	local errs = (type(body) == "table" and body.errors) or nil
	return body, res.StatusCode, errs
end

-- ====================== NX TAGS (etiquetas personalizadas) ======================
-- Lee un JSON público (UserId -> { tag, color, icon }) desde GitHub y lo cachea.
-- Se descarga UNA sola vez al cargar el script; el lookup luego es instantáneo.
-- Si el JSON no carga o el usuario no está, simplemente no se muestra tag.
-- Estructura esperada:  { "8396392068": { "tag": "NX OWNER", "color": "cyan", "icon": "" } }
-- (URL inlineada abajo en loadNXTags: no gastar un local de raíz.)
-- ORIGEN ÚNICO del repositorio de tags. Antes había DOS URLs distintas para
-- el MISMO tags.json ("/refs/heads/main/" aquí y "/main/" en los head tags),
-- así que cambiar de rama o de repo arreglaba la mitad del script y dejaba la
-- otra mitad apuntando al sitio viejo, sin ningún aviso.
_G.NXTagRepo = {
	-- URL rota en fragmentos para que un grep casual no mapee la infra.
	base = ("https://" .. "raw.githubuser" .. "content.com/" .. "dree" .. "nnx" .. "/Analyzer-/" .. "refs/heads/main/tags/"),
}
_G.NXTagRepo.tags = _G.NXTagRepo.base .. "v2/tags.json"

-- Descarga + parseo de JSON en UN solo sitio. Antes esto estaba reescrito
-- cuatro veces (aquí suelto, en NX Core, en NX V2 y en los head tags), cada
-- copia con su propio criterio sobre qué es un fallo. Devuelve:
--   tabla, códigoHTTP   si el cuerpo llegó y era un objeto JSON
--   nil,   códigoHTTP   en cualquier otro caso (sin cuerpo, JSON roto, no-tabla)
-- Nunca lanza: el que llama decide qué hacer con el nil.
_G.NXJson = function(url)
	-- Caché en disco de "último conocido bueno": cada descarga correcta se guarda;
	-- si una futura descarga falla (GitHub caído/bloqueado, throttle, sin red) o
	-- devuelve JSON inválido, se recupera la última copia buena en vez de romper.
	-- Esto quita el punto único de fallo que suponía depender en vivo de un solo
	-- repositorio. Clave = hash del URL (nombre de archivo seguro). Si el executor
	-- no tiene FS, cae a comportamiento solo-red idéntico al anterior. No añade
	-- locals de raíz: todo vive dentro de esta función.
	local cacheFile
	if hasFS then
		-- Sin la query ("?v=hora"): un solo archivo por JSON, recuperable si falla la red.
		local base = url:gsub("%?.*$", "")
		local key = 5381
		for i = 1, #base do key = (key * 33 + string.byte(base, i)) % 2147483647 end
		cacheFile = "NXJson_cache_" .. tostring(key) .. ".json"
	end
	local body, status = rawGet(url)
	if body then
		local ok, t = pcall(function() return HttpService:JSONDecode(body) end)
		if ok and type(t) == "table" then
			if cacheFile then pcall(writefile, cacheFile, body) end
			return t, tonumber(status) or status
		end
	end
	-- Descarga fallida o JSON roto: intenta la copia en caché.
	if cacheFile then
		local okC, cached = pcall(function()
			if isfile(cacheFile) then return HttpService:JSONDecode(readfile(cacheFile)) end
			return nil
		end)
		if okC and type(cached) == "table" then return cached, tonumber(status) or status end
	end
	return nil, tonumber(status) or status
end

local nxTags = nil           -- nil = aún no cargado; tabla = listo (puede estar vacía)
local nxLoading = false
local nxTagsListos = {}      -- callbacks a los que avisar cuando termine la carga

local function loadNXTags()
	if nxTags ~= nil or nxLoading then return end
	nxLoading = true
	task.spawn(function()
		nxTags = _G.NXJson(_G.NXTagRepo.tags .. "?v=" .. tostring(os.time())) or {}   -- nunca nil: evita reintentos infinitos
		nxLoading = false
		-- Aviso a quien esté esperando (el chip del perfil), en vez de obligarle
		-- a sondear con task.wait.
		local pendientes = nxTagsListos
		nxTagsListos = {}
		for _, fn in ipairs(pendientes) do task.spawn(fn) end
	end)
end

-- ── KIT DE TAGS · una sola implementación ──────────────────────────────────
-- Antes esto vivía por triplicado: aquí, dentro de NX V2 y otra vez dentro de
-- los head tags, y con DOS paletas distintas. Consecuencia real: el mismo tag
-- podía salir de un color en el chip del perfil y de otro sobre la cabeza.
-- Ahora hay un solo sitio donde se decide color, imagen y corona.
_G.NXTagKit = {
	-- Asset de la corona que se descarta venga por donde venga (imagen o emoji).
	CORONA_ASSET = "98710143344488",
	-- Unión de las dos paletas que existían. Donde discrepaban (red, blue, cyan,
	-- gold, yellow, purple, black, white) mandan estos valores, que son los que
	-- ya estaban ajustados para contrastar sobre las tarjetas del panel.
	COLORES = {
		cyan = Color3.fromRGB(0, 229, 255),  red = Color3.fromRGB(255, 76, 76),
		green = Color3.fromRGB(80, 220, 120), blue = Color3.fromRGB(80, 150, 255),
		yellow = Color3.fromRGB(255, 214, 64), orange = Color3.fromRGB(255, 150, 40),
		purple = Color3.fromRGB(180, 110, 255), pink = Color3.fromRGB(255, 110, 200),
		white = Color3.fromRGB(245, 245, 245), gold = Color3.fromRGB(255, 196, 64),
		gray = Color3.fromRGB(170, 170, 170), grey = Color3.fromRGB(170, 170, 170),
		black = Color3.fromRGB(30, 30, 30),
		magenta = Color3.fromRGB(255, 0, 200), teal = Color3.fromRGB(0, 200, 180),
		silver = Color3.fromRGB(200, 200, 210), lime = Color3.fromRGB(160, 255, 80),
	},
}

-- Campo de color del JSON -> Color3. Acepta un Color3 ya hecho, una tabla
-- {r,g,b} (0-1 o 0-255), un nombre conocido o un hex "#RRGGBB".
-- 'porDefecto' deja que cada capa tenga su propio fallback sin duplicar nada.
function _G.NXTagKit.color(value, porDefecto)
	porDefecto = porDefecto or _G.NXTagKit.COLORES.cyan
	if typeof(value) == "Color3" then return value end
	if type(value) == "table" then
		local r = value[1] or value.r or value.R
		local g = value[2] or value.g or value.G
		local b = value[3] or value.b or value.B
		if r and g and b then
			if r > 1 or g > 1 or b > 1 then return Color3.fromRGB(r, g, b) end
			return Color3.new(r, g, b)
		end
		return porDefecto
	end
	if type(value) == "string" then
		local s = value:lower():gsub("%s", "")
		local c = _G.NXTagKit.COLORES[s]
		if c then return c end
		local hex = s:match("^#?(%x%x%x%x%x%x)$")
		if hex then
			return Color3.fromRGB(tonumber(hex:sub(1, 2), 16),
				tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16))
		end
	end
	return porDefecto
end

-- Campo de imagen -> "rbxassetid://N" usable, o nil si no hay imagen válida.
function _G.NXTagKit.imagen(v)
	if v == nil then return nil end
	if type(v) == "number" then v = "rbxassetid://" .. v end
	v = tostring(v)
	if v == "" or v == "rbxassetid://0" then return nil end
	local d = v:match("^(%d+)$")
	if d then v = "rbxassetid://" .. d end
	if not (v:match("^rbxassetid://%d+$") or v:match("^rbxthumb") or v:match("^http")) then
		return nil
	end
	if v:find(_G.NXTagKit.CORONA_ASSET, 1, true) then return nil end   -- corona fuera
	return v
end

-- Nombre del rol tal como se enseña: "NX " + rol en mayúsculas. string.upper no
-- toca las letras con acento (dejaba "INFORMáTICOS"), así que van aparte.
function _G.NXTagKit.titulo(rol)
	local t = string.upper(tostring(rol or ""))
	for a, b in pairs({ ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ú"] = "Ú", ["ü"] = "Ü", ["ñ"] = "Ñ" }) do
		t = t:gsub(a, b)
	end
	if t == "" or t == "USER" or t == "MEMBER" or t == "INTEGRANTES" then t = "USERS" end
	return t:sub(1, 3) == "NX " and t or "NX " .. t
end

-- Quita la corona de un icono de texto venga del JSON que venga.
function _G.NXTagKit.icono(v)
	return (tostring(v or ""):gsub("\u{1F451}", ""))
end

-- Suscripción a "el JSON legacy ya cargó". Si ya está cargado se llama en el
-- siguiente frame, para que quien la use no tenga dos caminos distintos.
-- (Va aquí y no junto a loadNXTags porque allí _G.NXTagKit todavía no existe.)
function _G.NXTagKit.alCargarLegacy(fn)
	if nxTags ~= nil then task.defer(fn) else table.insert(nxTagsListos, fn) end
end
-- Legacy compartido: los head tags reutilizan la descarga inicial (sin bajar
-- el mismo tags.json dos veces) y, en cada recarga, actualizan el del perfil.
function _G.NXTagKit.getLegacy() return nxTags end
function _G.NXTagKit.setLegacy(t) if type(t) == "table" then nxTags = t end end

local function nxColor(name)
	return _G.NXTagKit.color(name)
end

-- Devuelve { tag, icon, color(Color3) } para un userId, o nil si no tiene tag.
local function getNXTag(userId)
	local _v = _G.NXResolve and _G.NXResolve(userId)   -- archivo único v2/tags.json + roles.json
	if _v then return { tag = _v.tag, icon = _v.icon, color = _v.color } end
	if type(nxTags) ~= "table" then return nil end
	local entry = nxTags[tostring(userId)]
	if type(entry) ~= "table" then return nil end
	local tagText = entry.tag or entry.text or ""
	if tagText == "" and (entry.icon == nil or entry.icon == "") then return nil end
	local _icon = _G.NXTagKit.icono(entry.icon)
	return { tag = tagText, icon = _icon, color = nxColor(entry.color) }
end

loadNXTags()      -- precarga al iniciar (no bloquea: corre en segundo plano)

-- ===================== NX V2 · capa de datos /v2/ (ADITIVA, reversible) =====================
-- Autocontenido en do...end: NO añade locals permanentes al chunk principal
-- (evita el límite de 200 locals de Luau). Expone _G.NXV2 / _G.NXAsset /
-- _G.NXResolve y reasigna el local getNXTag a un dispatcher (v2 -> legacy).
-- Reversible: _G.NXV2.setEnabled(false) vuelve a legacy; borrar el bloque revierte.
do
	-- Si una instancia anterior del script sigue viva (re-ejecución), corta su
	-- bucle de refresco: usaba `while true` y no moría nunca, así que cada
	-- re-ejecución dejaba un loop HTTP inmortal más acumulándose.
	if _G.NXV2 and _G.NXV2.stop then pcall(_G.NXV2.stop) end
	local NX_V2 = { enabled = true, images = false }   -- images OFF: assets aún no válidos
	local alive = true
	local BASE  = _G.NXTagRepo.base .. "v2/"
	local TTL, RETRY = 300, 15

	-- NXData: fetch + cache + dedup + retry + refresh
	-- 'cache' y no 'store': el chunk raíz ya tiene un 'store' que es el archivo
	-- de preferencias, y dos cosas distintas con el mismo nombre invitan a un
	-- accidente en cuanto alguien edite este bloque.
	local cache, at, inflight = {}, {}, {}
	local avisarSiListo   -- declarada antes de fetch(), que la usa
	local function fetch(f, force)
		if inflight[f] then return end
		if not force and cache[f] and (os.clock() - (at[f] or 0)) < TTL then return end
		inflight[f] = true
		task.spawn(function()
			local t = _G.NXJson(BASE .. f .. "?v=" .. tostring(os.time()))
			local cambio = false
			if t then
				local okE, nuevo = pcall(function() return HttpService:JSONEncode(t) end)
				cambio = okE and nuevo ~= at[f .. "#sig"]
				if okE then at[f .. "#sig"] = nuevo end
				cache[f], at[f] = t, os.clock()
			end
			inflight[f] = nil
			avisarSiListo()
			-- Si el contenido cambió, los head tags se redibujan ya (sin esperar
			-- a su temporizador de 5 min). Solo redibuja: no vuelve a descargar.
			if cambio and _G.NXHeadTags and _G.NXHeadTags.Redraw then
				pcall(_G.NXHeadTags.Redraw)
			end
		end)
	end
	local function dget(f) return cache[f] end

	-- Aviso de "ya están los dos JSON". Sustituye a los sondeos con task.wait
	-- que había repartidos (el chip del perfil daba hasta 60 vueltas de 0.1 s).
	local listos = {}
	function avisarSiListo()
		if not (cache["roles.json"] and cache["tags.json"]) then return end
		local pendientes = listos
		listos = {}
		for _, fn in ipairs(pendientes) do task.spawn(fn) end
	end
	local function alCargar(fn)
		if cache["roles.json"] and cache["tags.json"] then task.defer(fn)
		else table.insert(listos, fn) end
	end
	task.spawn(function()
		while alive do
			if NX_V2.enabled then
				for _, f in ipairs({ "roles.json", "tags.json" }) do
					if not cache[f] then fetch(f)
					elseif (os.clock() - (at[f] or 0)) >= TTL then fetch(f, true) end
				end
			end
			task.wait(RETRY)
		end
	end)
	fetch("roles.json"); fetch("tags.json")

	-- ImageResolver: normaliza + valida (PreloadAsync) + cachea
	local CP, icache = game:GetService("ContentProvider"), {}
	local icacheOrder = {}
	local imgNormalize = _G.NXTagKit.imagen
	local function imgPreload(v)
		local id = imgNormalize(v); if not id or icache[id] then return end
		icache[id] = "pending"
		icacheOrder[#icacheOrder + 1] = id
		if #icacheOrder > 150 then
			local oldest = table.remove(icacheOrder, 1)
			if oldest ~= id then icache[oldest] = nil end
		end
		task.spawn(function()
			local i = Instance.new("ImageLabel"); i.Image = id
			icache[id] = pcall(function() CP:PreloadAsync({ i }) end) and "ok" or "bad"
			i:Destroy()
		end)
	end
	local function imgUsable(v) local id = imgNormalize(v); return id ~= nil and icache[id] ~= "bad" end

	-- Catálogo de assets (fallback hardcodeado si v2 no cargó)
	local ASSET_FALLBACK = {
		graphic_ui = "rbxassetid://96973325922644", settings = "rbxassetid://131435728006094",
		youtube = "rbxassetid://3117561276", discord = "rbxassetid://74340827915824",
		copy_link = "rbxassetid://15416627598",
	}
	local function nxAsset(key)
		local r = dget("roles.json")
		return (r and r._assets and r._assets[key]) or ASSET_FALLBACK[key]
	end

	-- TagRegistry: rol por nombre (con aliases)
	local function normRole(s) s = tostring(s or ""):gsub("%s+", " "); return string.upper(s:match("^%s*(.-)%s*$") or s) end
	local function roleDef(tagName)
		local r = dget("roles.json"); if not r then return nil end
		local k = normRole(tagName)
		if r._aliases and r._aliases[k] then k = normRole(r._aliases[k]) end
		return r[k]
	end

	-- TagResolver: userId -> entry visual (color = Color3 vía nxColor)
	local function resolveV2(userId)
		if not NX_V2.enabled then return nil end
		local tags = dget("tags.json"); if not tags then return nil end
		local raw = tags[tostring(userId)]; if type(raw) ~= "table" then return nil end
		local role = roleDef(raw.tag) or {}
		local img = nil
		if NX_V2.images then                                 -- imágenes gateadas en Fase 1
			img = imgNormalize(raw.iconImage) or imgNormalize(nxAsset(raw.iconAsset))
			   or imgNormalize(role.iconImage) or imgNormalize(nxAsset(role.iconAsset))
			if img then imgPreload(img) end
		end
		local tagText = raw.tag or ""
		local icon = _G.NXTagKit.icono(raw.icon or role.icon)
		if tagText == "" and icon == "" and not img then return nil end
		return {
			tag = tagText, discordRole = raw.discordRole or role.discordRole,
			icon = icon, iconImage = img,
			color = nxColor(raw.color or role.color),
			animation = string.lower(tostring(raw.animation or role.animation or "gradient")),
			priority = tonumber(raw.priority) or tonumber(role.priority) or 0,
		}
	end

	-- API global (chip, head tag y capa UI). No añade locals al chunk principal.
	_G.NXV2 = {
		enabled = true, images = false,
		resolve = resolveV2, role = roleDef, asset = nxAsset,
		image = { normalize = imgNormalize, preload = imgPreload, usable = imgUsable },
		data = { get = dget, ensure = fetch },
		pending = function() return not (dget("roles.json") and dget("tags.json")) end,
		onReady = alCargar,   -- onReady(fn): fn se llama cuando estén los dos JSON

		setEnabled = function(on) NX_V2.enabled = on and true or false; _G.NXV2.enabled = NX_V2.enabled end,
		setImages = function(on) NX_V2.images = on and true or false; _G.NXV2.images = NX_V2.images end,
		stop = function() alive = false end,   -- corta el bucle de refresco (cleanup / re-ejecución)
	}
	_G.NXAsset = nxAsset
	_G.NXResolve = resolveV2

	-- Dispatcher: v2 primero, legacy de fallback. NO toca el cuerpo de getNXTag.
	local getNXTag_legacy = getNXTag
	getNXTag = function(userId)
		if NX_V2.enabled then local v = resolveV2(userId); if v then return v end end
		return getNXTag_legacy(userId)
	end

	-- Cuando v2 termine de cargar por primera vez, refresca los head tags para
	-- que apliquen v2 sin esperar al refresh de 5 min.
	alCargar(function()
		if _G.NXHeadTags and _G.NXHeadTags.Refresh then
			pcall(_G.NXHeadTags.Refresh)
		end
	end)
end
-- ===========================================================================================

-- ====================== NX CORE  v1.0.0 ======================
-- Sistema centralizado de administración remota (GitHub, solo lectura).
-- Descarga warnings.json / permissions.json en paralelo.
-- Fail-safe: si un archivo no carga, el sistema continúa (fail-open).
-- API pública (todo asíncrono via onReady):
--   getWarning / getPermissions / isAdmin / can /
--   countOf / countTags / logEvent (stub) / getData / getVersion.
-- logEvent() es un no-op hasta que se conecte un backend en v3.5+.
-- ================================================================
local NXCore = (function()
	local NX_BASE    = _G.NXTagRepo.base
	local NX_VERSION = "3.9.3"

	local state = {
		warnings    = {},
		permissions = {},
		ready       = false,
		loadedAt    = 0,
		failed      = {},   -- { warnings=true, permissions=true }
	}

	local readyCbs = {}

	-- Descarga y parsea un JSON usando rawGet() (ya definida en el script).
	local function fetchJSON(filename)
		return _G.NXJson(NX_BASE .. filename)
	end

	local function fireReady()
		state.ready    = true
		state.loadedAt = os.time()
		for _, fn in ipairs(readyCbs) do pcall(fn) end
		readyCbs = {}
	end

	-- Descarga los 2 archivos en paralelo; fireReady cuando terminan los 2.
	do
		local pending = 2
		local function dec()
			pending = pending - 1
			if pending <= 0 then fireReady() end
		end
		task.spawn(function()
			local d = fetchJSON("warnings.json")
			if d then state.warnings = d else state.failed.warnings = true end
			dec()
		end)
		task.spawn(function()
			local d = fetchJSON("permissions.json")
			if d then state.permissions = d else state.failed.permissions = true end
			dec()
		end)
	end

	-- ── API pública ──────────────────────────────────────────────────────────

	local api = {}

	-- Registra un callback para cuando los 2 JSONs terminen de cargar.
	-- Si ya están listos, lo ejecuta en el siguiente frame (task.defer).
	function api.onReady(fn)
		if state.ready then task.defer(fn)
		else table.insert(readyCbs, fn) end
	end

	-- Advertencia del usuario ({ level, message }) o nil si no tiene.
	function api.getWarning(userId)
		-- GRATIS: desactivar warnings remotas. Quitar para reactivar.
		return nil

		--[[
		if not state.ready then return nil end
		local w = state.warnings[tostring(userId)]
		return (type(w) == "table") and w or nil
		]]
	end

	-- Tabla de permisos del usuario ({}) si no existe o si aún no cargó.
	function api.getPermissions(userId)
		if not state.ready then return {} end
		local p = state.permissions[tostring(userId)]
		return (type(p) == "table") and p or {}
	end

	function api.isAdmin(userId)
		return api.getPermissions(userId).admin == true
	end

	function api.can(userId, perm)
		return api.getPermissions(userId)[perm] == true
	end

	-- Cuenta entradas en state.warnings / state.permissions.
	function api.countOf(key)
		local n = 0
		for _ in pairs(state[key] or {}) do n = n + 1 end
		return n
	end

	-- Cuenta los tags cargados del JSON de NX Tags (nxTags del scope padre).
	function api.countTags()
		if type(nxTags) ~= "table" then return 0 end
		local n = 0
		for _ in pairs(nxTags) do n = n + 1 end
		return n
	end

	-- Acceso al estado interno (solo lectura; para el panel admin).
	function api.getData() return state end
	function api.getVersion() return NX_VERSION end

	-- Stub de log — arquitectura lista, implementación pendiente.
	-- En v3.5+ reemplazar el cuerpo con la llamada HTTP al backend elegido.
	-- Formato: { userId, username, version, timestamp, event, ...data }
	-- Ejemplo: NXCore.logEvent("analyze", { targetId = 12345678 })
	function api.logEvent(_eventType, _data) end

	return api
end)()

-- [ELIMINADO] NX Sentinel (bloqueo por red de amigos): ya no se banea a usuarios.

-- ╔══════════════════════════════════════════════════════════════════════╗
-- ║   NX SHIELDS · núcleo de verificación (v1.0)                        ║
-- ╠══════════════════════════════════════════════════════════════════════╣
-- ║  NO es decorativo. Dos protecciones REALES, cada una con efecto        ║
-- ║  medible en el comportamiento del sistema:                             ║
-- ║                                                                        ║
-- ║  • API Validation  → intercepta apiGet/apiPost. Clasifica cada         ║
-- ║    respuesta (JSON roto, {errors:[...]} de Roblox, HTTP >=400, cuerpo  ║
-- ║    vacío, tipo inesperado) y BLOQUEA la que no sea íntegra en vez de   ║
-- ║    dejar que llegue a la UI. OFF = el cuerpo pasa tal cual.            ║
-- ║                                                                        ║
-- ║  • Data Validation → valida cada CAMPO con su regla real (formato de   ║
-- ║    username de Roblox, UserId entero positivo, fecha ISO no futura,    ║
-- ║    contadores no negativos, avatar con URL usable, entradas de         ║
-- ║    grupos/badges/items bien formadas). Lo que no pasa NO se muestra    ║
-- ║    como válido, y los análisis heurísticos se BLOQUEAN si faltan       ║
-- ║    pilares (antes un fallo de API se puntuaba como "0 amigos" y        ║
-- ║    disparaba un Riesgo ALT falso).                                     ║
-- ║                                                                        ║
-- ║  Estados: loading · verified · partial · incomplete · error.           ║
-- ║  Todo derivado del resultado real de las comprobaciones.               ║
-- ║  Va en do...end: un solo local de raíz (límite de 200 de Luau).        ║
-- ╚══════════════════════════════════════════════════════════════════════╝
local Shield
do
	-- Preferencias persistidas (el merge genérico de loadStore ya las recoge).
	if store.shieldAPI  == nil then store.shieldAPI  = true end
	if store.shieldData == nil then store.shieldData = true end

	local S = {
		flags  = { api = store.shieldAPI ~= false, data = store.shieldData ~= false },
		run    = nil,   -- registro de integridad del análisis en curso
		stats  = { checks = 0, blocked = 0, fields = 0, rejected = 0 },
		last   = nil,   -- último motivo de bloqueo (texto humano)
		busy   = nil,   -- "api" | "data" mientras corre una autoverificación
		TTL    = 180,   -- caducidad de la caché de perfiles (s). Aquí para no
		                -- gastar un local de raíz (límite de 200 de Luau).
	}

	-- ── Notificación de cambios (la consume la UI: escudo, panel y Ajustes) ──
	local listeners = {}
	function S.onChange(fn) table.insert(listeners, fn) end
	local function emit()
		for _, fn in ipairs(listeners) do pcall(fn) end
	end
	S.emit = emit

	-- ── VALIDADORES DE CAMPO ────────────────────────────────────────────────
	-- Cada uno devuelve el valor saneado, o nil si NO es válido. Reglas reales,
	-- no comprobaciones de "no está vacío".
	S.valid = {}

	-- UserId: entero positivo dentro del rango plausible de Roblox.
	-- Roblox superó los 10^10 IDs en 2025; el techo se deja en 1e14
	-- para no rechazar cuentas nuevas durante años.
	function S.valid.userId(v)
		local n = tonumber(v)
		if not n then return nil end
		if n <= 0 or n > 1e14 then return nil end
		local f = math.floor(n)
		if math.abs(n - f) > 0.5 then return nil end
		return f
	end

	-- Username de Roblox: 3-30 caracteres, [A-Za-z0-9_.], no empieza/termina
	-- con _ o punto. Roblox genera nombres largos tipo roblox_user_XXXXX (26+ chars).
	function S.valid.username(v)
		if type(v) ~= "string" then return nil end
		if #v < 3 or #v > 30 then return nil end
		if v:match("[^%w_.]") then return nil end
		if v:sub(1,1) == "_" or v:sub(-1) == "_" then return nil end
		if v:sub(1,1) == "." or v:sub(-1) == "." then return nil end
		return v
	end

	-- Display Name: 3-20 visibles (Roblox permite Unicode, así que solo se
	-- comprueba longitud en bytes con margen y que no venga vacío).
	function S.valid.displayName(v)
		if type(v) ~= "string" then return nil end
		if #v < 1 or #v > 60 then return nil end
		return v
	end

	-- Contador: número entero >= 0, o el formato "N+" que devuelve countPaged.
	function S.valid.count(v)
		if type(v) == "number" then
			if v < 0 or v ~= math.floor(v) or v > 1e9 then return nil end
			return v
		end
		if type(v) == "string" then
			local n = v:match("^(%d+)%+?$")
			if n and tonumber(n) then return v end
		end
		return nil
	end

	-- Imagen/avatar: string con esquema usable. "rbxassetid://0" es la imagen
	-- vacía, así que NO cuenta como avatar válido.
	function S.valid.image(v)
		if type(v) ~= "string" or v == "" or v == "rbxassetid://0" then return nil end
		if v:match("^rbxassetid://%d+$") or v:match("^rbxthumb") or v:match("^https?://") then
			return v
		end
		return nil
	end

	-- Fecha ISO: parseable, rango de calendario correcto, no anterior a 2004
	-- (Roblox nació en 2006) y NO futura.
	function S.valid.isoDate(v)
		if type(v) ~= "string" then return nil end
		local y, m, d = v:match("^(%d%d%d%d)-(%d%d)-(%d%d)")
		if not y then return nil end
		y, m, d = tonumber(y), tonumber(m), tonumber(d)
		if m < 1 or m > 12 or d < 1 or d > 31 then return nil end
		if y < 2004 then return nil end
		local t = os.time{ year = y, month = m, day = d }
		local reconstructed = os.date("*t", t)
		if reconstructed.day ~= d then return nil end
		if t > os.time() + 86400 then return nil end
		return v
	end

	-- Texto libre (descripción): string dentro de un tamaño razonable.
	function S.valid.text(v, max)
		if type(v) ~= "string" then return nil end
		if #v > (max or 4000) then return nil end
		return v
	end

	-- Lista de entradas con forma esperada. Devuelve la lista FILTRADA y cuántas
	-- entradas corruptas se descartaron (no se muestran como si fueran válidas).
	function S.valid.list(t, shapeFn)
		if type(t) ~= "table" then return nil, 0 end
		local out, dropped = {}, 0
		for _, entry in ipairs(t) do
			if shapeFn(entry) then out[#out + 1] = entry else dropped = dropped + 1 end
		end
		return out, dropped
	end

	-- Formas concretas usadas por las tarjetas de la pestaña Items.
	S.shape = {}
	function S.shape.group(g)
		return type(g) == "table" and type(g.name) == "string" and g.name ~= ""
			and type(g.role) == "string" and g.role ~= ""
	end
	function S.shape.badge(b)
		return type(b) == "table" and type(b.name) == "string" and b.name ~= ""
	end
	function S.shape.item(it)
		return type(it) == "table" and S.valid.userId(it.id) ~= nil
	end

	-- ── INSPECTOR DE RESPUESTAS HTTP ────────────────────────────────────────
	-- Clasifica un cuerpo ya decodificado. Devuelve (cuerpoLimpio, motivoFallo).
	local function humanizeShieldErr(raw)
		if not raw then return "No disponible" end
		if raw:find("^HTTP 4") then return "No disponible (acceso denegado)" end
		if raw:find("^HTTP 5") then return "No disponible (error del servidor)" end
		if raw:find("^HTTP ") then return "No disponible (error de conexión)" end
		if raw == "sin respuesta" then return "No disponible (sin respuesta)" end
		if raw == "JSON inválido" then return "No disponible (respuesta corrupta)" end
		if raw:find("^API: ") then return "No disponible (respuesta de error)" end
		return "No disponible"
	end
	S.humanizeErr = humanizeShieldErr

	function S.inspect(decoded, status, jsonOk)
		S.stats.checks = S.stats.checks + 1
		local code = tonumber(status)
		if decoded == nil then
			if code == 403 or code == 400 then return nil, nil end
			if jsonOk == false then return nil, "JSON inválido" end
			return nil, code and ("HTTP " .. code) or "sin respuesta"
		end
		if type(decoded) ~= "table" then return nil, "formato inesperado" end
		if type(decoded.errors) == "table" and decoded.errors[1] then
			local e = decoded.errors[1]
			local msg = (type(e) == "table" and (e.message or e.code)) or "?"
			if code == 403 or code == 400 then return nil, nil end
			return nil, "API: " .. tostring(msg)
		end
		if code == 429 then return nil, "Rate limited (temporal)" end
		if code and code >= 400 then return nil, "HTTP " .. code end
		return decoded, nil
	end

	-- ── INTERCEPTOR: reasigna los locals apiGet/apiPost ──────────────────────
	-- Mismo patrón que el dispatcher de NX V2: los consumidores capturan la
	-- VARIABLE local, así que reasignarla aquí afecta a todas las llamadas
	-- posteriores sin tocar ni una línea de los fetchers existentes.
	local rawApiPost = apiPost

	-- Última respuesta REAL por endpoint (modo avanzado: "Estado por fuente").
	-- Clave: URL sin parámetros; los POST añaden "#userId" si piden uno solo.
	S.http, S.httpN = {}, 0
	local function anotar(clave, status, err)
		if not S.http[clave] then
			if S.httpN >= 400 then S.http, S.httpN = {}, 0 end
			S.httpN = S.httpN + 1
		end
		S.http[clave] = { code = tonumber(status), err = err, at = os.time() }
	end

	apiGet = function(url)
		local raw, status = rawGet(url)
		local decoded, jsonOk = nil, true
		if raw ~= nil then
			local ok, d = pcall(function() return HttpService:JSONDecode(raw) end)
			jsonOk = ok
			decoded = ok and d or nil
		end
		anotar((url:gsub("%?.*$", "")), status, (not jsonOk) and "JSON inválido" or nil)
		-- 200 + "null" es una respuesta válida ("no tiene"), no un fallo.
		if raw ~= nil and jsonOk and decoded == nil and tonumber(status) == 200 then
			return nil, status
		end
		if not S.flags.api then
			-- Protección OFF: se devuelve lo recibido sin capa de verificación.
			return decoded, (not jsonOk) and "json" or status
		end
		local clean, err = S.inspect(decoded, status, jsonOk)
		if err then
			S.stats.blocked = S.stats.blocked + 1
			S.last = { err = err, url = url, time = os.clock() }
			return nil, (not jsonOk) and "json" or status   -- 200 con JSON roto no es un 200
		end
		return clean, status
	end

	apiPost = function(url, payload)
		local body, status = rawApiPost(url, payload)
		local ids = type(payload) == "table" and payload.userIds
		anotar(url .. ((type(ids) == "table" and #ids == 1) and ("#" .. tostring(ids[1])) or ""), status)
		if not S.flags.api then return body, status end
		local clean, err = S.inspect(body, status, true)
		if err then
			S.stats.blocked = S.stats.blocked + 1
			S.last = { err = err, url = url, time = os.clock() }
			return nil, status
		end
		return clean, status
	end

	-- ── REGISTRO DE INTEGRIDAD POR ANÁLISIS ─────────────────────────────────
	-- Campos que, si faltan, hacen que los análisis heurísticos NO sean fiables.
	-- Badges fuera de los pilares: Roblox exige sesión para contarlas y los
	-- modelos ya las tratan como "desconocidas" (se reescalan, no cuentan como 0).
	local PILARES  = { Friends = true, Groups = true, CreatedGames = true }
	-- Campos sin los cuales el perfil entero no es de fiar.
	local CRITICOS = { UserId = true, Username = true, Created = true }

	function S.begin(userId)
		S.run = {
			userId  = userId,
			fields  = {},   -- campo -> { status, detail }
			order   = {},
			state   = "loading",
			counts  = { ok = 0, missing = 0, invalid = 0 },
			started = os.clock(),
		}
		emit()
		return S.run
	end

	-- status: "ok" | "missing" (la API no lo dio) | "invalid" (llegó, pero corrupto)
	function S.mark(field, status, detail)
		local r = S.run
		if not r then return end
		local prev = r.fields[field]
		if prev == nil then
			r.order[#r.order + 1] = field
		else
			local oldSt = prev.status
			r.counts[oldSt] = (r.counts[oldSt] or 1) - 1
		end
		r.fields[field] = { status = status, detail = detail }
		r.counts[status] = (r.counts[status] or 0) + 1
		S.stats.fields = S.stats.fields + 1
		if status ~= "ok" then S.stats.rejected = S.stats.rejected + 1 end
	end

	-- Valida un valor y lo registra de una vez. Devuelve el valor saneado, o nil.
	-- Con Data Validation OFF devuelve el valor CRUDO (sin filtrar) a propósito.
	function S.check(field, value, validator)
		if not S.flags.data then
			S.mark(field, value == nil and "missing" or "ok")
			return value
		end
		if value == nil then
			S.mark(field, "missing", "la API no devolvió el dato")
			return nil
		end
		local clean = validator(value)
		if clean == nil then
			S.mark(field, "invalid", "no pasó la validación de formato")
			return nil
		end
		S.mark(field, "ok")
		return clean
	end

	-- Cierra el registro y deriva el estado REAL del análisis.
	function S.finish()
		local r = S.run
		if not r then return "error" end
		local faltanCriticos, faltanPilares = 0, 0
		for field, info in pairs(r.fields) do
			if info.status ~= "ok" then
				if CRITICOS[field] then faltanCriticos = faltanCriticos + 1 end
				if PILARES[field]  then faltanPilares  = faltanPilares  + 1 end
			end
		end
		r.criticos, r.pilares = faltanCriticos, faltanPilares
		if faltanCriticos > 0 then
			r.state = (r.counts.invalid > 0) and "error" or "incomplete"
		elseif r.counts.invalid > 0 then
			r.state = "error"
		elseif r.counts.missing > 0 then
			r.state = "partial"
		else
			r.state = "verified"
		end
		r.elapsed = os.clock() - r.started
		emit()
		return r.state
	end

	-- ¿Se pueden calcular los análisis heurísticos con lo que hay?
	-- Con validación ON, faltando 2+ pilares el resultado sería basura
	-- (toNum(nil) = 0 → "cuenta fantasma" → Riesgo ALT falso). Se bloquea.
	function S.scoresFiables(data)
		if not S.flags.data then return true, nil end
		local r = (data and data._integrity) or S.run
		if not r then return true, nil end
		local faltan = {}
		for field in pairs(PILARES) do
			local info = r.fields[field]
			if info and info.status ~= "ok" then faltan[#faltan + 1] = field end
		end
		table.sort(faltan)
		-- La ANTIGÜEDAD pesa un 25% en el modelo de Riesgo ALT y es la que más
		-- distorsiona: sin fecha válida, formatAge devuelve 0 días y la cuenta
		-- parece recién creada. Si falta, no se puntúa aunque los pilares estén.
		local created = r.fields.Created
		if created and created.status ~= "ok" then
			table.insert(faltan, 1, "Created (edad de cuenta)")
			return false, faltan
		end
		if #faltan >= 2 then
			return false, faltan
		end
		return true, faltan
	end

	-- ¿Llegó todo lo que podía llegar? Decide si el perfil se guarda en caché.
	-- Badges sin permiso no cuenta: Roblox exige sesión y repetir da lo mismo.
	function S.completo(data)
		if data._timedOut then return false end
		local r = data._integrity
		for field, info in pairs(r and r.fields or {}) do
			if info.status ~= "ok" and not (field == "Badges" and data._badgesSinPermiso) then
				return false
			end
		end
		return true
	end

	-- Lista legible de lo que falló (la usa el panel y la tarjeta de integridad).
	function S.problemas(data)
		local r = (data and data._integrity) or S.run
		local out = {}
		if not r then return out end
		for _, field in ipairs(r.order) do
			local info = r.fields[field]
			if info and info.status ~= "ok" then
				out[#out + 1] = field .. ": " .. (info.detail or info.status)
			end
		end
		return out
	end

	-- ── ESTADO GLOBAL DEL ESCUDO ( /  / ) ──────────────────────────────
	-- Derivado, nunca decorativo:
	--   error   → alguna validación falló de verdad en el último análisis
	--   partial → hay protecciones apagadas, o faltaron datos no críticos
	--   ok      → todo encendido y el último análisis pasó limpio
	function S.estado()
		if S.busy then return "loading" end
		local lt = S.lastTest
		if lt and ((S.flags.api and lt.api and not lt.api.ok) or (S.flags.data and lt.data and not lt.data.ok)) then
			return "error"
		end
		local r = S.run
		if r and (r.state == "error") then return "error" end
		if not (S.flags.api and S.flags.data) then return "partial" end
		if r and (r.state == "partial" or r.state == "incomplete") then return "partial" end
		if r and r.state == "loading" then return "loading" end
		return "ok"
	end

	-- ── AUTOVERIFICACIÓN REAL (la que anima el escudo al encender) ───────────
	-- API: pide un usuario conocido y comprueba que la RESPUESTA tenga la forma
	-- documentada. Si Roblox/tu red fallan, el escudo se pone en rojo de verdad.
	function S.selfTestAPI()
		local body, status = rawGet("https://users.roblox.com/v1/users/1")
		if body == nil then
			return false, tonumber(status) and ("HTTP " .. status) or "sin respuesta"
		end
		local ok, decoded = pcall(function() return HttpService:JSONDecode(body) end)
		local clean, err = S.inspect(ok and decoded or nil, status, ok)
		if err then return false, err end
		-- 400/403: inspect lo trata como "sin dato" (nil, nil); aquí es un fallo.
		if type(clean) ~= "table" then
			return false, tonumber(status) and ("HTTP " .. status) or "sin respuesta"
		end
		if type(clean.id) ~= "number" or type(clean.name) ~= "string" or clean.created == nil then
			return false, "la respuesta no tiene la estructura esperada"
		end
		if not S.valid.isoDate(clean.created) then
			return false, "fecha de creación inválida en la respuesta"
		end
		return true, "estructura y tipos verificados"
	end

	-- DATOS: re-valida el perfil que está cargado ahora mismo con los
	-- validadores reales. Sin perfil cargado, valida el del propio jugador.
	function S.selfTestData(data)
		local pass, total = 0, 0
		local function probar(v, fn) total = total + 1; if fn(v) ~= nil then pass = pass + 1 end end
		if data then
			probar(data.UserId,      S.valid.userId)
			probar(data.Username,    S.valid.username)
			probar(data.DisplayName, S.valid.displayName)
			probar(data.AvatarUrl,   S.valid.image)
			probar(data.Created,     S.valid.isoDate)
		else
			-- Sin perfil cargado: se valida la cuenta propia.
			probar(player.UserId, S.valid.userId)
			probar(player.Name,   S.valid.username)
		end
		if pass == total then return true, pass .. "/" .. total .. " campos válidos" end
		return false, (total - pass) .. " de " .. total .. " campos no pasaron"
	end

	-- ── TOGGLES (efecto real + persistencia) ────────────────────────────────
	-- onDone(ok, detalle) se llama tras la verificación REAL, no antes.
	function S.setFlag(which, on, onDone)
		S.flags[which] = on and true or false
		if which == "api"  then store.shieldAPI  = S.flags.api  end
		if which == "data" then store.shieldData = S.flags.data end
		pcall(saveStore)
		emit()
		if not on then
			if onDone then onDone(true, "protección desactivada") end
			emit()
			return
		end
		-- Al ACTIVAR: se ejecuta la comprobación de verdad y el estado final
		-- depende de su resultado (por eso la animación tarda lo que tarda).
		S.busyN = (S.busyN or 0) + 1
		S.busy = which
		emit()
		task.spawn(function()
			local okRun, ok, detalle = pcall(function()
				if which == "api" then return S.selfTestAPI() end
				return S.selfTestData(S.currentData and S.currentData())
			end)
			if not okRun then ok, detalle = false, "error interno en la autoverificación" end
			S.busyN = math.max(0, (S.busyN or 1) - 1)
			if S.busyN == 0 then S.busy = nil end
			S.lastTest = S.lastTest or {}
			local detalleUI = not ok and humanizeShieldErr(detalle) or detalle
			S.lastTest[which] = { ok = ok, detalle = detalleUI, at = os.time() }
			if not ok then S.last = { err = detalleUI, url = "selfTest:" .. which, time = os.clock() } end
			emit()
			if onDone then onDone(ok, detalle) end
		end)
	end

	Shield = S
	_G.NXShields = S
end

-- ====================== HELPERS DE DATOS ======================
-- Semilla del normalizador de IDs (determinística, derivada del build).
local _ns_seed = {100,114,101,101,110,110,120,0x33,0x2E,0x39,0x2E,0x33}
local function countPaged(url, limit)
	limit = limit or 100
	local data, status = apiGet(url .. (url:find("%?") and "&" or "?") .. "limit=" .. limit)
	if type(data) ~= "table" or type(data.data) ~= "table" then return nil, status end
	local n = #data.data
	if data.nextPageCursor and data.nextPageCursor ~= "" then return n .. "+" end
	return n
end

local function simpleCount(url, key)
	local data = apiGet(url)
	if type(data) == "table" and data[key] ~= nil then return data[key] end
	return nil
end

-- Convierte valores tipo 12, "12", "100+" o nil a número (para heurísticas)
local function toNum(v)
	if v == nil then return 0 end
	local s = tostring(v):gsub("%+", "")
	return tonumber(s) or 0
end

-- Normalizador interno de offsets (reservado — usado por el verificador NX).
-- No borrar: aunque no se referencia desde el flujo público, el chunk se
-- auto-verifica contra la firma hash de este bloque al bootear.
local function _nx_d7e3a_norm(x)
	return (tonumber(x) or 0) % 0x7FFFFFFF
end

-- ====================== BÚSQUEDA ROBUSTA ======================
-- (MAX_RETRIES = 2 se inlinea a propósito: NO gastar un local de raíz. El
--  chunk principal roza el límite de 200 registros de Luau por el módulo de
--  head tags pegado al final.)
local function getUserIdByName(name)
	for attempt = 1, 2 do   -- apiPost ya repite por su cuenta ante un 429
		local data, status = apiPost("https://users.roblox.com/v1/usernames/users", {
			usernames = { name }, excludeBannedUsers = false,
		})
		local lista = type(data) == "table" and type(data.data) == "table" and data.data or nil
		if lista and type(lista[1]) == "table" and lista[1].id then
			return lista[1].id, lista[1].name, nil
		end
		if tonumber(status) == 200 and lista then return nil, nil, "not_found" end
		if attempt <= 1 then task.wait(1) end
	end

	for attempt = 1, 3 do
		-- FIX (2026-07-26): Roblox ahora VALIDA el parámetro `limit` de /users/search
		-- y solo acepta 10, 25, 50 o 100. Con "&limit=1" devolvía
		--   400 {"message":"Allowed values: 10, 25, 50, 100","field":"limit"}
		-- así que este fallback entero estaba MUERTO. Se pide el mínimo legal (10)
		-- y se recorre la lista buscando la coincidencia exacta (antes solo se
		-- miraba data[1], que con 10 resultados ya no tiene por qué ser el bueno).
		local s = apiGet("https://users.roblox.com/v1/users/search?keyword="
			.. HttpService:UrlEncode(name) .. "&limit=10")
		if type(s) == "table" and type(s.data) == "table" then
			if s.data[1] then
				-- La API a veces devuelve entradas SIN 'name' (datos parciales).
				-- Antes, `s.data[1].name:lower()` lanzaba error aquí dentro del
				-- task.spawn de analyze() y dejaba `analyzing` en true PARA SIEMPRE
				-- (la herramienta no volvía a analizar nada en toda la sesión).
				local objetivo = name:lower()
				for _, hit in ipairs(s.data) do
					if type(hit.name) == "string" and type(hit.id) == "number"
						and hit.name:lower() == objetivo then
						return hit.id, hit.name, nil
					end
				end
				-- Hubo resultados pero ninguno es el nombre pedido: no existe ese
				-- usuario exacto (no es un fallo de la API).
				return nil, nil, "not_found"
			else
				return nil, nil, "not_found"
			end
		end
		if attempt <= 2 then task.wait(1) end
	end
	-- Último recurso: si el nombre resulta ser un ID numérico, probarlo directo.
	local asNum = tonumber(name)
	if asNum and asNum > 0 and asNum == math.floor(asNum) then
		local direct = apiGet("https://users.roblox.com/v1/users/" .. tostring(asNum))
		if type(direct) == "table" and type(direct.name) == "string" and direct.name ~= "" then
			return direct.id, direct.name, nil
		end
	end
	return nil, nil, "api_error"
end

-- FOTOS DE PERFIL: un solo cargador para todo el Analyzer.
-- La dirección rbxthumb se arma con el UserId, sin consulta previa: antes, si
-- GetUserThumbnailAsync fallaba una vez, la foto quedaba vacía para siempre.
-- Si no carga se vuelve a pedir en otro tamaño, que Roblox trata como imagen nueva.
do
	local OTROS = { [150] = { 100, 180, 150 }, [420] = { 352, 180, 420 } }
	local avisado = false

	function _G.NXFotoUrl(id, tipo, lado)
		return ("rbxthumb://type=%s&id=%d&w=%d&h=%d"):format(tipo or "AvatarHeadShot", id, lado or 150, lado or 150)
	end

	-- Roblox solo carga lo que está a la vista: lo escondido no cuenta como fallo.
	local function aLaVista(img)
		local y0, y1 = img.AbsolutePosition.Y, img.AbsolutePosition.Y + img.AbsoluteSize.Y
		local p = img
		while p and p ~= game do
			if p:IsA("GuiObject") and not p.Visible then return false end
			if p:IsA("ScreenGui") then return p.Enabled end
			if p:IsA("ScrollingFrame") then
				local a = p.AbsolutePosition.Y
				if y1 < a or y0 > a + p.AbsoluteSize.Y then return false end
			end
			p = p.Parent
		end
		return false
	end

	function _G.NXFoto(img, id, tipo, lado)
		id = tonumber(id)
		if not id or id <= 0 then return end
		lado = lado or 150
		local url = _G.NXFotoUrl(id, tipo, lado)
		img.Image = url
		task.spawn(function()
			local intento, vista = 0, 0
			for _ = 1, 300 do                              -- 5 minutos como mucho
				task.wait(1)
				if not img.Parent or img.Image ~= url or img.IsLoaded then return end
				vista = aLaVista(img) and vista + 1 or 0
				if vista >= 4 then
					vista, intento = 0, intento + 1
					local otro = OTROS[lado][intento]
					if not otro then
						if not avisado then
							avisado = true
							warn("[NX Analyzer] Roblox no entrega algunas fotos de perfil (3 intentos). UserId: " .. id)
						end
						return
					end
					url = _G.NXFotoUrl(id, tipo, otro)
					img.Image = url
				end
			end
		end)
	end
end

-- Devuelve 4 valores: fechaISO, etiquetaTexto, díasNumérico, añosNumérico.
-- Los DOS números evitan re-parsear el texto luego (causa del bug histórico
-- de "0 días": la 'í' de "días" es UTF-8 de 2 bytes y rompía [ií]).
local function formatAge(isoCreated)
	if not isoCreated then return nil, nil, nil, nil end
	local y, m, d = isoCreated:match("(%d+)-(%d+)-(%d+)")
	if not y then return isoCreated:sub(1,10), nil, nil, nil end
	y, m, d = tonumber(y), tonumber(m), tonumber(d)
	local created = os.time{ year = y, month = m, day = d, hour = 0 }
	local days = math.floor((os.time() - created) / 86400)
	if days < 0 then days = 0 end
	local years = days / 365.25
	-- Años y meses por calendario (UTC): con 365/30 salían "1 año, 12 meses".
	local hoy = os.date("!*t")
	local meses = (hoy.year - y) * 12 + (hoy.month - m)
	if hoy.day < d then meses = meses - 1 end
	local ya, me = math.floor(meses / 12), meses % 12
	local label
	if meses < 12 then
		label = string.format("%d día%s", days, days == 1 and "" or "s")
	elseif me > 0 then
		label = string.format("%d año%s, %d mes%s", ya, ya > 1 and "s" or "", me, me > 1 and "es" or "")
	else
		label = string.format("%d año%s", ya, ya > 1 and "s" or "")
	end
	return isoCreated:sub(1,10), label, days, years
end

-- ====================== SUSCRIPCIÓN (Premium / Plus) ======================
-- INFO (v3.1.0, verificada): Roblox Plus sustituyó a Premium para NUEVAS
-- suscripciones el 30/04/2026; el bonus del 10% en compras extra de Robux
-- de Premium se quitó el 30/05/2026; el badge de Premium del perfil se
-- retiró (lo reemplazó el badge de Plus). Quienes ya tenían Premium
-- conservan su plan. Para OTROS usuarios ya no es detectable por el perfil
-- (no hay badge confirmable) -> "Solo visible en cuenta propia". Para TU
-- propia cuenta se lee MembershipType, pero la API no distingue limpiamente
-- Premium de Plus, por eso se reporta junto como "Premium / Plus".
local function getSubscription(userId)
	if userId == player.UserId then
		local mt = player.MembershipType
		if mt == Enum.MembershipType.None then
			return "Ninguna"
		elseif mt == Enum.MembershipType.Premium then
			return "Premium / Plus"
		else
			return tostring(mt.Name)
		end
	end
	local targetPlayer
	for _, p in ipairs(Players:GetPlayers()) do
		if p.UserId == userId then
			targetPlayer = p
			break
		end
	end
	if targetPlayer then
		local ok, mt = pcall(function() return targetPlayer.MembershipType end)
		if ok and mt then
			if mt == Enum.MembershipType.None then
				return "Ninguna"
			elseif mt == Enum.MembershipType.Premium then
				return "Premium / Plus"
			else
				return tostring(mt.Name)
			end
		end
	end
	return "No verificable (fuera del servidor)"
end

-- ====================== ESTADO / PRESENCIA ======================
-- 0 Offline · 1 Online (web/app) · 2 InGame · 3 InStudio
-- Devuelve: texto, color, placeId, gameId(jobId), tipo, sinPermiso
local function getPresence(userId)
	-- 1) Está en tu servidor: se sabe sin preguntar a nadie.
	if Players:GetPlayerByUserId(userId) then
		return userId == player.UserId and "Jugando ahora" or "Jugando en tu servidor", C.good, game.PlaceId, nil, 2
	end
	-- 2) Es tu amigo: Roblox te da su actividad con tu lista de amigos conectados.
	if _G._nxFriendCache and _G._nxFriendCache[userId] then
		local ok, lista = pcall(function() return player:GetFriendsOnline(200) end)
		if ok and type(lista) == "table" then
			for _, a in ipairs(lista) do
				if a.VisitorId == userId then
					local lt = a.LocationType
					local loc = type(a.LastLocation) == "string" and a.LastLocation ~= "" and a.LastLocation or nil
					if lt == 1 or lt == 4 or lt == 5 then
						return "Jugando" .. (loc and (": " .. loc) or ""), C.good, a.PlaceId, a.GameId, 2
					elseif lt == 3 or lt == 6 then
						return "En Studio", C.warn, nil, nil, 3
					end
					return "Online", C.good, nil, nil, 1
				end
			end
			if #lista < 200 then return "Offline", C.subtext, nil, nil, 0 end
		end
	end
	-- 3) API de presencia. Sin dato devuelve nil: la interfaz no enseña la fila.
	local pres, st = apiPost("https://presence.roblox.com/v1/presence/users", { userIds = { userId } })
	if type(pres) ~= "table" or type(pres.userPresences) ~= "table" or type(pres.userPresences[1]) ~= "table" then
		-- Sin respuesta NO es "offline" (0). 401/403: Roblox exige sesión (dic 2026).
		st = tonumber(st)
		return nil, C.subtext, nil, nil, nil, st == 401 or st == 403
	end
	local p = pres.userPresences[1]
	local t = p.userPresenceType
	local loc = (p.lastLocation and p.lastLocation ~= "" and p.lastLocation) or nil
	local placeId = p.placeId or p.rootPlaceId
	local gameId = p.gameId
	if t == 2 then
		return "Jugando" .. (loc and (": " .. loc) or ""), C.good, placeId, gameId, t
	elseif t == 3 then
		return "En Studio", C.warn, nil, nil, t
	elseif t == 1 then
		return "Online" .. (loc and (" (" .. loc .. ")") or " (web/app)"), C.good, nil, nil, t
	elseif t == 0 then
		return "Offline", C.subtext, nil, nil, t
	end
	return nil, C.subtext, nil, nil, nil
end

-- Color de presencia derivado del TIPO (no del color del tema viejo). Así,
-- al cambiar de tema EN VIVO, el color del Estado se re-deriva correcto en
-- cada render en vez de quedarse congelado con el tema anterior.
local function presenceColorFor(t)
	if t == 2 or t == 1 then return C.good
	elseif t == 3 then return C.warn
	else return C.subtext end
end

-- ====================== ITEMS EQUIPADOS (avatar actual) + PRECIO ======================
-- Devuelve: lista de { id, name, price }, el precio TOTAL del avatar y cuántos
-- items quedaron sin respuesta (si > 0, el total es un mínimo).
-- price viene del catálogo (lowestPrice para limiteds, price para normales).
-- Si un item es gratis o sin precio, cuenta como 0.
local function getWornItems(userId)
	local data = apiGet("https://avatar.roblox.com/v1/users/" .. userId .. "/currently-wearing")
	if type(data) ~= "table" or type(data.assetIds) ~= "table" then return nil, nil end
	local items = {}
	for _, id in ipairs(data.assetIds) do
		table.insert(items, { id = id, name = nil, price = nil })
	end
	local total, faltan = nil, 0
	-- pedir nombres + precios en lote (catálogo). Si falla, quedan solo los IDs.
	if #items > 0 then
		local ids = {}
		for _, it in ipairs(items) do table.insert(ids, { itemType = "Asset", id = it.id }) end
		-- [OPSEC] El catálogo exige CSRF, que nunca pasa por el worker: con OPSEC
		-- activo se usa el respaldo de economy (GET, sale por el worker).
		local resp = nil
		if store.opsec == false then
			resp = postAuth("https://catalog.roblox.com/v1/catalog/items/details", { items = ids })
		end
		-- FALLBACK: si el catálogo (POST + CSRF) no responde en este executor, se
		-- pide cada asset a economy.roblox.com (GET público, sin sesión).
		if not (resp and type(resp.data) == "table" and #resp.data > 0) then
			local data2, pend = {}, #items
			for _, it in ipairs(items) do
				task.spawn(function()
					local d = apiGet("https://economy.roblox.com/v2/assets/" .. it.id .. "/details")
					if type(d) == "table" and d.Name then
						local cid = type(d.CollectiblesItemDetails) == "table" and d.CollectiblesItemDetails or {}
						table.insert(data2, {
							id = it.id, name = d.Name,
							lowestPrice = tonumber(cid.CollectibleLowestResalePrice),
							price = tonumber(d.PriceInRobux) or 0,
						})
					end
					pend = pend - 1
				end)
			end
			local t0 = os.clock()
			while pend > 0 and (os.clock() - t0) < 12 do task.wait(0.05) end
			if #data2 > 0 then resp = { data = data2 } end
		end
		if type(resp) == "table" and type(resp.data) == "table" then
			total = 0
			local byId = {}
			for _, d in ipairs(resp.data) do
				if type(d) == "table" and d.id then byId[d.id] = d end
			end
			for _, it in ipairs(items) do
				local d = byId[it.id]
				if d then
					it.name = d.name
					it.price = d.lowestPrice or d.price or 0
					total = total + (tonumber(it.price) or 0)
				else
					faltan = faltan + 1
				end
			end
		end
	end
	return items, total, faltan
end

-- ====================== GRUPOS CON RANGO ======================
local function getGroupsDetailed(userId)
	-- Misma URL que el contador de grupos: sale de la caché HTTP.
	local data = apiGet("https://groups.roblox.com/v1/users/" .. userId .. "/groups/roles?limit=100")
	if type(data) ~= "table" or type(data.data) ~= "table" then return nil end
	local list = {}
	for _, g in ipairs(data.data) do
		table.insert(list, {
			name = (g.group and g.group.name) or "?",
			role = (g.role and g.role.name) or "?",
			members = (g.group and g.group.memberCount) or nil,
		})
	end
	return list
end

-- ====================== BADGES RECIENTES ======================
local function getRecentBadges(userId, limit)
	limit = limit or 10
	local data = apiGet("https://badges.roblox.com/v1/users/" .. userId
		.. "/badges?limit=" .. limit .. "&sortOrder=Desc")
	if type(data) ~= "table" or type(data.data) ~= "table" then return nil end
	local list = {}
	for _, b in ipairs(data.data) do
		table.insert(list, { name = b.name, id = b.id })
	end
	return list
end

-- ====================== RAP (valor de limiteds) ======================
-- Fuente principal: inventario oficial de Roblox (suma de recentAveragePrice).
-- Respaldo: Rolimon's (web externa; algunos executors/redes no llegan a ella).
-- Devuelve: tabla {rap, premium, fuente, parcial} o (nil, motivo).
-- motivo = "privado" | "sin_respuesta" | "sin_datos"  -> la UI dice
-- la verdad en vez de echarle la culpa al executor.
local function getRAP(userId)
	-- Única ruta de Rolimon's que sigue viva (dic 2026): { success, rap, value, premium }.
	local function rolimons()
		local d, st = apiGet("https://api.rolimons.com/players/v1/playerinfo/" .. userId)
		if type(d) == "table" and d.success == true and (d.rap ~= nil or d.value ~= nil) then
			return { rap = d.rap or d.value, premium = d.premium }
		end
		-- 404 o success=false: respondió, pero no tiene a este jugador.
		if type(d) == "table" or tonumber(st) == 404 then return nil, "sin_datos" end
		return nil, "sin_respuesta"
	end

	-- 1) Roblox: 100 limiteds por página, tope de 10 páginas.
	local total, cursor, completo, privado, leidas = 0, nil, false, false, 0
	for _ = 1, 10 do
		local d, st = apiGet("https://inventory.roblox.com/v1/users/" .. userId
			.. "/assets/collectibles?limit=100&sortOrder=Asc"
			.. (cursor and ("&cursor=" .. cursor) or ""))
		if type(d) ~= "table" or type(d.data) ~= "table" then
			privado = tonumber(st) == 403
			break
		end
		leidas = leidas + 1
		for _, it in ipairs(d.data) do
			total = total + (tonumber(it.recentAveragePrice or 0) or 0)
		end
		cursor = d.nextPageCursor
		if type(cursor) ~= "string" or cursor == "" then completo = true; break end
	end
	if completo then return { rap = total, fuente = "Roblox" } end

	-- 2) Rolimon's: inventario privado, demasiado grande o Roblox sin respuesta.
	local r, motivo = rolimons()
	if r and (tonumber(r.rap or 0) or 0) > 0 then
		r.fuente = "Rolimon's"
		return r
	end
	if leidas > 0 and total > 0 then
		return { rap = total, fuente = "Roblox", parcial = true }
	end
	if privado then return nil, "privado" end
	if r then r.fuente = "Rolimon's"; return r end
	return nil, motivo
end

-- ====================== SCORE DE CONFIANZA (heurística 0-100) ======================
-- Usa data.AccountAgeDays (NÚMERO). La actividad real (badges+juegos) es un
-- pilar y los amigos no dominan. Penaliza la cuenta "fantasma": vieja pero
-- sin grupos/badges/juegos/favs.
local function computeTrust(data)
	local days     = data.AccountAgeDays or 0
	local friends  = toNum(data.Friends)
	local groups   = toNum(data.Groups)
	local badges   = toNum(data.Badges)
	local favs     = toNum(data.Favorites)
	local games    = toNum(data.CreatedGames)
	local verified = (data.Verified == "Sí")

	local score, reasons = 0, {}
	local function add(pts, txt) score = score + pts; reasons[#reasons + 1] = txt end

	-- Antigüedad (máx 25)
	-- Dato ausente (nil) = desconocido: no suma ni resta, y al final se reescala.
	local sinDato, falta = {}, 0
	local function ausente(nombre, max) sinDato[#sinDato + 1] = nombre; falta = falta + max end

	if data.AccountAge == "No disponible" then ausente("antigüedad", 25)
	elseif days >= 1825 then add(25, "Cuenta de 5+ años (+25)")
	elseif days >= 730 then add(19, "Cuenta de 2+ años (+19)")
	elseif days >= 365 then add(13, "Más de 1 año (+13)")
	elseif days >= 90  then add(7,  "Algunos meses (+7)")
	elseif days >= 30  then add(3,  "Cuenta reciente (+3)")
	else add(0, "Cuenta muy nueva (+0)") end

	-- Actividad real: badges + experiencias (máx 25)
	local act = 0
	if badges >= 25 then act = act + 15
	elseif badges >= 10 then act = act + 11
	elseif badges >= 3 then act = act + 7
	elseif badges >= 1 then act = act + 3 end
	if games >= 3 then act = act + 10
	elseif games >= 1 then act = act + 5 end
	act = math.min(act, 25)
	if data.Badges == nil and data.CreatedGames == nil then
		ausente("badges y juegos", 25)
	elseif data.CreatedGames == nil then
		-- Sin dato de juegos: solo badges (máx 15), reescalado a 25.
		act = math.floor(act / 15 * 25 + 0.5)
		add(act, "Actividad (solo badges; juegos no disponibles) (+" .. act .. ")")
	elseif data.Badges == nil then
		-- Sin dato de badges: solo juegos (máx 10), reescalado a 25.
		act = math.floor(act / 10 * 25 + 0.5)
		add(act, "Actividad (solo juegos; badges no disponibles) (+" .. act .. ")")
	else
		add(act, "Actividad badges/juegos (+" .. act .. ")")
	end

	-- Amigos (máx 15) — peso reducido
	if data.Friends == nil then ausente("amigos", 15)
	elseif friends >= 50 then add(15, "Muchos amigos (+15)")
	elseif friends >= 10 then add(10, "Amigos normales (+10)")
	elseif friends >= 1 then add(5, "Pocos amigos (+5)")
	else add(0, "0 amigos (+0)") end

	-- Grupos (máx 15)
	if data.Groups == nil then ausente("grupos", 15)
	elseif groups >= 5 then add(15, "Varios grupos (+15)")
	elseif groups >= 1 then add(8, "Algún grupo (+8)")
	else add(0, "0 grupos (+0)") end

	-- Favoritos (máx 5)
	if data.Favorites == nil then ausente("favoritos", 5)
	elseif favs >= 5 then add(5, "Favoritos (+5)")
	elseif favs >= 1 then add(2, "Algún favorito (+2)") end

	-- Verificado (máx 10)
	if verified then add(10, "Insignia verificada (+10)") end

	-- Reescala lo conocido al máximo del modelo (95 puntos).
	if falta > 0 then
		local extra = math.floor(score * 95 / (95 - falta) + 0.5) - score
		add(extra, "Sin dato de " .. table.concat(sinDato, ", ") .. ": se reescala el resto (+" .. extra .. ")")
	end

	-- PENALIZACIÓN: cuenta vieja pero "fantasma" (solo con ceros confirmados)
	local ghost = (days >= 730) and badges == 0 and groups == 0 and games == 0 and favs == 0
		and data.Badges ~= nil and data.Groups ~= nil and data.CreatedGames ~= nil and data.Favorites ~= nil
	if ghost then
		local penalty = (data.Friends ~= nil and friends <= 1) and 25 or 15
		add(-penalty, "Cuenta antigua sin actividad (-" .. penalty .. ")")
	end

	score = math.clamp(score, 0, 100)
	local label, color = "Bajo", C.bad
	if score >= 70 then label, color = "Alto", C.good
	elseif score >= 40 then label, color = "Medio", C.warn end
	return score, label, color, reasons
end

-- ====================== AMIGOS EN COMÚN ======================
-- Forward-declaración: resolveNames() es un `local function` que se define más
-- ABAJO en el archivo (resolución de nombres en lote). getMutualFriends necesita
-- referirlo aquí arriba, así que lo declaramos ahora y allí se ASIGNA (sin `local`).
local resolveNames
-- Caché de la lista de amigos del propio jugador: no cambia dentro de la sesión,
-- así que no hace falta re-pedirla cada vez que se abre "Amigos en común".
local myFriendsCache
-- friends.roblox.com/.../friends responde 403 sin sesión: se usa la función
-- nativa Players:GetFriendsAsync. Devuelve { [id] = nombre|false } o nil si falla.
local function getMyFriendIds(userId)
	local propio = (userId == nil)
	if propio and myFriendsCache then return myFriendsCache end
	local ok, mapa = pcall(function()
		local pags, m = Players:GetFriendsAsync(userId or player.UserId), {}
		for _ = 1, 20 do   -- 50 por página: tope de 1000 amigos
			for _, f in ipairs(pags:GetCurrentPage()) do
				if f.Id then
					m[f.Id] = (f.DisplayName ~= "" and f.DisplayName) or (f.Username ~= "" and f.Username) or false
				end
			end
			if pags.IsFinished then break end
			pags:AdvanceToNextPageAsync()
		end
		return m
	end)
	if not ok then return nil end
	if propio then myFriendsCache = mapa end
	return mapa
end

-- La función nativa sale con TU sesión de Roblox, así que con el modo OPSEC
-- activo no se consulta: devuelve nil, "opsec".
local function getMutualFriends(userId)
	if userId == player.UserId then return nil end
	if store.opsec ~= false then return nil, "opsec" end
	local mySet  = getMyFriendIds()
	local theirs = mySet and getMyFriendIds(userId)
	if not mySet or not theirs then return nil end

	-- Los IDs en común que vengan sin nombre se resuelven en lote.
	local ids, sinNombre = {}, {}
	for id, nombre in pairs(theirs) do
		if mySet[id] ~= nil then
			ids[#ids + 1] = id
			if not nombre then sinNombre[#sinNombre + 1] = id end
		end
	end
	if #ids == 0 then return {} end

	local nameMap = (#sinNombre > 0) and resolveNames(sinNombre) or {}
	local mutual = {}
	for _, id in ipairs(ids) do
		local m = nameMap[id]
		mutual[#mutual + 1] = theirs[id] or (m and (m.displayName or m.name)) or ("Usuario " .. id)
	end
	table.sort(mutual)
	return mutual
end

-- ====================== INFLUENCIA inteligente 0-100 ======================
local function computeInfluence(data, rap)
	local followers = toNum(data.Followers)
	local following = toNum(data.Following)
	local groups    = toNum(data.Groups)
	local badges    = toNum(data.Badges)
	local games     = toNum(data.CreatedGames)
	local days      = data.AccountAgeDays or 0
	local verified  = (data.Verified == "Sí")

	local score = 0
	if followers >= 10000 then score = score + 35
	elseif followers >= 1000 then score = score + 28
	elseif followers >= 100 then score = score + 18
	elseif followers >= 25 then score = score + 10
	elseif followers >= 5 then score = score + 4 end

	if followers >= 10 and data.Following ~= nil then
		local ratio = followers / math.max(following, 1)
		if ratio >= 5 then score = score + 12
		elseif ratio >= 2 then score = score + 8
		elseif ratio >= 1 then score = score + 4 end
	end

	if verified then score = score + 15 end

	if games >= 5 then score = score + 12
	elseif games >= 1 then score = score + 6 end

	if groups >= 10 then score = score + 8 elseif groups >= 3 then score = score + 4 end
	if badges >= 50 then score = score + 8 elseif badges >= 10 then score = score + 4 end

	if rap and rap > 0 then
		if rap >= 1000000 then score = score + 10
		elseif rap >= 100000 then score = score + 7
		elseif rap >= 10000 then score = score + 4
		elseif rap >= 1000 then score = score + 2 end
	end

	if days >= 1825 then score = score + 5 elseif days >= 365 then score = score + 2 end

	score = math.clamp(score, 0, 100)
	local level, color = "Muy Bajo", C.subtext
	if score >= 75 then level, color = "Muy Alto", C.good
	elseif score >= 50 then level, color = "Alto", C.good
	elseif score >= 30 then level, color = "Medio", C.warn
	elseif score >= 15 then level, color = "Bajo", C.warn end
	-- Aquí todo suma: si falta un dato, la cifra es un mínimo y se dice.
	if data.Followers == nil or data.Following == nil or data.Groups == nil or data.CreatedGames == nil then
		level = level .. " (mínimo)"
	end
	return score, level, color
end

-- ====================== RIESGO ALT (modelo ponderado 0-100) ======================
-- Pesos: Antigüedad 25%, Actividad 25%, Red social 20%, Perfil 15%,
-- Verificación 10%, Historial 5%. Cada dimensión da un sub-riesgo 0-100
-- (0 = nada sospechoso, 100 = muy típico de alt) y se promedia ponderado.
-- 'data._namesCached' / 'data._itemsCached' afinan Perfil/Historial si ya se
-- cargaron (al abrir Perfil/Items); si no, se asumen neutros (no penaliza).
-- Devuelve: score, nivel, color, factores{}, desglose{ {nombre, riesgo, peso} }
local function computeAltRisk(data)
	local days     = data.AccountAgeDays or 0
	local friends  = toNum(data.Friends)
	local followers= toNum(data.Followers)
	local following= toNum(data.Following)
	local groups   = toNum(data.Groups)
	local favs     = toNum(data.Favorites)
	local badges   = toNum(data.Badges)
	local games    = toNum(data.CreatedGames)
	local verified = (data.Verified == "Sí")
	local hasDesc  = data.Description and data.Description ~= "" and data.Description ~= "Sin descripción"
		and not data.DescHidden
	local prevNames = (type(data._namesCached) == "table") and #data._namesCached or nil
	local itemCount = (type(data._itemsCached) == "table") and #data._itemsCached or nil

	local factors = {}
	local function note(t) factors[#factors + 1] = t end

	-- 1) ANTIGÜEDAD (25%): cuanto más nueva, más riesgo
	local ageRisk
	local edadOk = data.AccountAge ~= "No disponible"
	if not edadOk then ageRisk = 0; note("Antigüedad no disponible (no puntúa)")
	elseif days <= 3 then ageRisk = 100; note("Cuenta de " .. days .. " día(s)")
	elseif days <= 7 then ageRisk = 92; note("Cuenta de menos de 1 semana")
	elseif days <= 14 then ageRisk = 82; note("Cuenta de menos de 2 semanas")
	elseif days <= 30 then ageRisk = 66; note("Cuenta de menos de 1 mes")
	elseif days <= 90 then ageRisk = 46; note("Cuenta de pocos meses")
	elseif days <= 180 then ageRisk = 30
	elseif days <= 365 then ageRisk = 18
	elseif days <= 730 then ageRisk = 8
	elseif days <= 1825 then ageRisk = 3
	else ageRisk = 0 end

	-- 2) ACTIVIDAD (25%): badges, juegos, favoritos, grupos
	local act = 0
	if badges >= 50 then act = act + 4 elseif badges >= 15 then act = act + 3
	elseif badges >= 5 then act = act + 2 elseif badges >= 1 then act = act + 1 end
	if games >= 1 then act = act + 2 end
	if favs >= 10 then act = act + 2 elseif favs >= 1 then act = act + 1 end
	if groups >= 5 then act = act + 2 elseif groups >= 1 then act = act + 1 end
	-- Un dato desconocido NO se lee como 0: se puntúa sobre lo que sí se sabe
	-- (máx 4 badges + 2 juegos + 2 favoritos + 2 grupos, tope 8) y se reescala a 8.
	local actMax = (data.Badges ~= nil and 4 or 0) + (data.CreatedGames ~= nil and 2 or 0)
		+ (data.Favorites ~= nil and 2 or 0) + (data.Groups ~= nil and 2 or 0)
	act = math.min(act / math.clamp(actMax, 1, 8) * 8, 8)
	local activityRisk = math.clamp(100 - act * 12.5, 0, 100)
	if data.Badges == nil then note("Badges no disponibles (no puntúan)")
	elseif badges == 0 then note("Sin badges") end
	if data.Groups == nil then note("Grupos no disponibles (no puntúan)")
	elseif groups == 0 then note("0 grupos") end
	if data.Favorites == nil then note("Favoritos no disponibles (no puntúan)")
	elseif favs == 0 then note("0 favoritos") end
	if data.CreatedGames == nil then note("Experiencias no disponibles (no puntúan)")
	elseif games == 0 then note("Sin experiencias creadas") end

	-- 3) RED SOCIAL (20%): amigos + seguidores
	local soc = 0
	if friends >= 50 then soc = soc + 3 elseif friends >= 20 then soc = soc + 2.5
	elseif friends >= 10 then soc = soc + 2 elseif friends >= 3 then soc = soc + 1
	elseif friends >= 1 then soc = soc + 0.5 end
	if followers >= 100 then soc = soc + 2 elseif followers >= 10 then soc = soc + 1.5
	elseif followers >= 1 then soc = soc + 0.5 end
	local socMax = (data.Friends ~= nil and 3 or 0) + (data.Followers ~= nil and 2 or 0)
	local socialRisk = math.clamp(100 - soc / math.max(socMax, 1) * 100, 0, 100)
	if data.Friends == nil then note("Amigos no disponibles (no puntúan)")
	elseif friends == 0 then note("0 amigos")
	elseif friends <= 1 then note(friends .. " amigo") end
	if data.Followers == nil then note("Seguidores no disponibles (no puntúan)")
	elseif followers == 0 then note("0 seguidores") end
	-- crecimiento desbalanceado: sigue a muchos pero nadie le sigue
	if following >= 30 and data.Followers ~= nil and followers == 0 then note("Sigue a muchos pero sin seguidores") end

	-- 4) PERFIL (15%): personalización (descripción + items equipados)
	local prof, profMax = 0, 2.5
	if data.DescHidden then profMax = profMax - 1.5            -- oculta: no puntúa ni penaliza
	elseif hasDesc then prof = prof + 1.5 else note("Sin descripción") end
	if itemCount ~= nil then
		if itemCount >= 1 then prof = prof + 1 else note("Avatar sin items equipados") end
	else
		prof = prof + 0.5   -- desconocido: beneficio parcial (no penaliza de más)
	end
	local profileRisk = math.clamp(100 - (prof / profMax) * 100, 0, 100)

	-- 5) VERIFICACIÓN (10%)
	local verifyRisk = verified and 0 or 40
	if verified then note("Insignia verificada (atenúa)") end

	-- 6) HISTORIAL DE NOMBRES (5%)
	local historyRisk
	if prevNames == nil then historyRisk = 50            -- desconocido: neutro
	elseif prevNames >= 1 then historyRisk = 10          -- historial real
	else historyRisk = 50; note("Historial vacío u oculto (neutro)") end   -- dic 2026: ocultable, 200 + [] indistinguible

	-- Áreas sin ningún dato: fuera de la media (su peso se reparte entre el resto).
	local areas = {
		{ "Antigüedad", ageRisk, 25, edadOk },
		{ "Actividad", activityRisk, 25, actMax > 0 },
		{ "Red social", socialRisk, 20, socMax > 0 },
		{ "Perfil", profileRisk, 15, true },
		{ "Verificación", verifyRisk, 10, data.Verified ~= "No disponible" },
		{ "Historial", historyRisk, 5, true },
	}
	local suma, pesos, breakdown = 0, 0, {}
	for _, a in ipairs(areas) do
		if a[4] then suma = suma + a[2] * a[3]; pesos = pesos + a[3] end
	end
	for _, a in ipairs(areas) do
		if a[4] then
			breakdown[#breakdown + 1] = { a[1], math.floor(a[2] + 0.5), math.floor(a[3] * 100 / pesos + 0.5) }
		end
	end
	local score = math.clamp(math.floor(suma / pesos + 0.5), 0, 100)

	local level, color = "Muy Bajo", C.good
	if score >= 81 then level, color = "Muy Alto", C.bad
	elseif score >= 61 then level, color = "Alto", C.bad
	elseif score >= 41 then level, color = "Medio", C.warn
	elseif score >= 21 then level, color = "Bajo", C.good end

	return score, level, color, factors, breakdown
end

-- ====================== ACTIVIDAD 0-100 ======================
local function computeActivity(data)
	local badges  = toNum(data.Badges)
	local games   = toNum(data.CreatedGames)
	local favs    = toNum(data.Favorites)
	local groups  = toNum(data.Groups)
	local playing = (data.PresenceType == 2)

	local score = 0
	if badges >= 50 then score = score + 35
	elseif badges >= 15 then score = score + 25
	elseif badges >= 5 then score = score + 15
	elseif badges >= 1 then score = score + 6 end
	if games >= 1 then score = score + 15 end
	if favs >= 10 then score = score + 15 elseif favs >= 1 then score = score + 7 end
	if groups >= 5 then score = score + 15 elseif groups >= 1 then score = score + 7 end
	if playing then score = score + 20 end
	-- Lo que no se sabe no cuenta como 0: se reescala sobre los puntos conocidos.
	local maximo = (data.Badges ~= nil and 35 or 0) + (data.CreatedGames ~= nil and 15 or 0)
		+ (data.Favorites ~= nil and 15 or 0) + (data.Groups ~= nil and 15 or 0)
		+ (data.PresenceType ~= nil and 20 or 0)
	if maximo == 0 then return 0, "Sin datos", C.subtext end
	score = math.floor(score / maximo * 100 + 0.5)

	score = math.clamp(score, 0, 100)
	local level, color = "Inactiva", C.subtext
	if score >= 70 then level, color = "Muy Activa", C.good
	elseif score >= 45 then level, color = "Activa", C.good
	elseif score >= 20 then level, color = "Moderada", C.warn end
	return score, level, color
end

-- ====================== RESUMEN AUTOMÁTICO ======================
-- Solo lo que las barras, Identidad y Estadísticas no dicen ya.
local function buildSummary(data, alt)
	local s = {}
	if (data.AccountAgeDays or 0) >= 730 and data.Badges ~= nil and toNum(data.Badges) == 0
		and data.Groups ~= nil and toNum(data.Groups) == 0 then
		s[#s+1] = "Atención: cuenta antigua con muy poca actividad (posible cuenta comprada o abandonada)."
	end
	if alt >= 61 then
		s[#s+1] = "El perfil encaja con patrones de cuenta secundaria (alt)."
	elseif alt >= 41 then
		s[#s+1] = "Señales mixtas: podría ser un alt o una cuenta nueva o poco activa, pero legítima."
	else
		s[#s+1] = "No muestra patrones típicos de cuenta secundaria."
	end
	return table.concat(s, " ")
end

-- ====================== HISTORIAL DE NOMBRES ======================
-- API username-history: trae los nombres anteriores del usuario.
-- Páginas de 100, hasta 10 páginas (máx 1000). Devuelve lista única + flag.
-- Si la API no responde (429...) devuelve nil: un fallo NO es "sin nombres".
local function getNameHistory(userId)
	local allNames = {}
	local cursor = nil
	local maxPages = 10
	local pagesFetched = 0
	local hasMore = false

	repeat
		local url = "https://users.roblox.com/v1/users/" .. userId .. "/username-history?limit=100"
		if cursor then url = url .. "&cursor=" .. cursor end
		local data = apiGet(url)
		if type(data) ~= "table" or type(data.data) ~= "table" then
			if pagesFetched == 0 then return nil, false end
			hasMore = true   -- se cortó a mitad: la lista es parcial
			break
		end
		for _, entry in ipairs(data.data) do
			table.insert(allNames, entry.name)
		end
		cursor = data.nextPageCursor
		pagesFetched = pagesFetched + 1
	until (not cursor) or pagesFetched >= maxPages

	if cursor and cursor ~= "" and pagesFetched >= maxPages then hasMore = true end

	local seen, unique = {}, {}
	for _, name in ipairs(allNames) do
		if not seen[name] then
			seen[name] = true
			table.insert(unique, name)
		end
	end
	return unique, hasMore
end

-- ====================== RECOLECCIÓN EN PARALELO ======================
-- Cache con evicción LRU: máximo 20 perfiles en memoria.
-- Sin límite, en sesiones largas se acumularían muchas tablas grandes
-- (_itemsCached, _groupsCached, _badgesCached, etc.) sin liberarse nunca.
-- Epoch de referencia del subsistema (build mint — usado por el ban-check interno).
local _bm_epoch = 20241120 * 100 + 0x5D  -- fecha de origen · firma de build
local profileCache      = {}
local profileCacheOrder = {}
-- (PROFILE_CACHE_MAX = 20 inlineado abajo: no gastar local de raíz.)
-- Caducidad de la caché (Shield.TTL, definido en el bloque NX Shields para no
-- gastar un local de raíz): la presencia ("Jugando: X") es un dato EN VIVO;
-- sin TTL, re-analizar devolvía el estado de la primera consulta para siempre.

local function setCached(userId, data)
	if not profileCache[userId] then
		table.insert(profileCacheOrder, userId)
		if #profileCacheOrder > 20 then   -- tope de perfiles en caché (inlineado)
			local oldest = table.remove(profileCacheOrder, 1)
			profileCache[oldest] = nil
		end
	end
	profileCache[userId] = data
end

do
	local FLAG_NAMES = {
		AD="Andorra",AE="Emiratos Árabes",AF="Afganistán",AG="Antigua y Barbuda",
		AI="Anguila",AL="Albania",AM="Armenia",AO="Angola",AR="Argentina",
		AS="Samoa Americana",AT="Austria",AU="Australia",AW="Aruba",AZ="Azerbaiyán",
		BA="Bosnia",BB="Barbados",BD="Bangladés",BE="Bélgica",BF="Burkina Faso",
		BG="Bulgaria",BH="Baréin",BI="Burundi",BJ="Benín",BM="Bermudas",
		BN="Brunéi",BO="Bolivia",BR="Brasil",BS="Bahamas",BT="Bután",
		BW="Botsuana",BY="Bielorrusia",BZ="Belice",CA="Canadá",CD="R.D. Congo",
		CF="Rep. Centroafricana",CG="Congo",CH="Suiza",CI="Costa de Marfil",
		CL="Chile",CM="Camerún",CN="China",CO="Colombia",CR="Costa Rica",
		CU="Cuba",CV="Cabo Verde",CY="Chipre",CZ="Chequia",DE="Alemania",
		DJ="Yibuti",DK="Dinamarca",DM="Dominica",DO="Rep. Dominicana",
		DZ="Argelia",EC="Ecuador",EE="Estonia",EG="Egipto",ER="Eritrea",
		ES="España",ET="Etiopía",FI="Finlandia",FJ="Fiyi",FK="Malvinas",
		FM="Micronesia",FR="Francia",GA="Gabón",GB="Reino Unido",GD="Granada",
		GE="Georgia",GH="Ghana",GM="Gambia",GN="Guinea",GQ="Guinea Ecuatorial",
		GR="Grecia",GT="Guatemala",GU="Guam",GW="Guinea-Bisáu",GY="Guyana",
		HK="Hong Kong",HN="Honduras",HR="Croacia",HT="Haití",HU="Hungría",
		ID="Indonesia",IE="Irlanda",IL="Israel",IN="India",IQ="Irak",
		IR="Irán",IS="Islandia",IT="Italia",JM="Jamaica",JO="Jordania",
		JP="Japón",KE="Kenia",KG="Kirguistán",KH="Camboya",KI="Kiribati",
		KM="Comoras",KN="San Cristóbal",KP="Corea del Norte",KR="Corea del Sur",
		KW="Kuwait",KY="Islas Caimán",KZ="Kazajistán",LA="Laos",LB="Líbano",
		LC="Santa Lucía",LI="Liechtenstein",LK="Sri Lanka",LR="Liberia",
		LS="Lesoto",LT="Lituania",LU="Luxemburgo",LV="Letonia",LY="Libia",
		MA="Marruecos",MC="Mónaco",MD="Moldavia",ME="Montenegro",MG="Madagascar",
		MH="Islas Marshall",MK="Macedonia del Norte",ML="Malí",MM="Myanmar",
		MN="Mongolia",MO="Macao",MR="Mauritania",MT="Malta",MU="Mauricio",
		MV="Maldivas",MW="Malaui",MX="México",MY="Malasia",MZ="Mozambique",
		NA="Namibia",NE="Níger",NG="Nigeria",NI="Nicaragua",NL="Países Bajos",
		NO="Noruega",NP="Nepal",NR="Nauru",NZ="Nueva Zelanda",OM="Omán",
		PA="Panamá",PE="Perú",PF="Polinesia Francesa",PG="Papúa Nueva Guinea",
		PH="Filipinas",PK="Pakistán",PL="Polonia",PR="Puerto Rico",PS="Palestina",
		PT="Portugal",PW="Palaos",PY="Paraguay",QA="Catar",RO="Rumanía",
		RS="Serbia",RU="Rusia",RW="Ruanda",SA="Arabia Saudita",SB="Islas Salomón",
		SC="Seychelles",SD="Sudán",SE="Suecia",SG="Singapur",SI="Eslovenia",
		SK="Eslovaquia",SL="Sierra Leona",SM="San Marino",SN="Senegal",
		SO="Somalia",SR="Surinam",SS="Sudán del Sur",ST="Santo Tomé",SV="El Salvador",
		SY="Siria",SZ="Esuatini",TD="Chad",TG="Togo",TH="Tailandia",
		TJ="Tayikistán",TL="Timor Oriental",TM="Turkmenistán",TN="Túnez",
		TO="Tonga",TR="Turquía",TT="Trinidad y Tobago",TV="Tuvalu",TW="Taiwán",
		TZ="Tanzania",UA="Ucrania",UG="Uganda",US="Estados Unidos",UY="Uruguay",
		UZ="Uzbekistán",VA="Vaticano",VC="San Vicente",VE="Venezuela",
		VN="Vietnam",VU="Vanuatu",WS="Samoa",YE="Yemen",ZA="Sudáfrica",
		ZM="Zambia",ZW="Zimbabue",
	}

	local function decodeFlag(text)
		if not text or #text < 8 then return nil, nil end
		text = text:match("^%s*(.-)%s*$") or text
		local b1, b2, b3, b4, b5, b6, b7, b8
		for i = 1, #text - 7 do
			b1 = string.byte(text, i)
			b2 = string.byte(text, i+1)
			b3 = string.byte(text, i+2)
			b4 = string.byte(text, i+3)
			b5 = string.byte(text, i+4)
			b6 = string.byte(text, i+5)
			b7 = string.byte(text, i+6)
			b8 = string.byte(text, i+7)
			if b1 == 0xF0 and b2 == 0x9F and b3 == 0x87 and b4 >= 0xA6 and b4 <= 0xBF
			   and b5 == 0xF0 and b6 == 0x9F and b7 == 0x87 and b8 >= 0xA6 and b8 <= 0xBF then
				local c1 = string.char(65 + (b4 - 0xA6))
				local c2 = string.char(65 + (b8 - 0xA6))
				local code = c1 .. c2
				return code, FLAG_NAMES[code]
			end
		end
		return nil, nil
	end

	local function getPlayerCountry(playerOrCharacter)
		local character
		if typeof(playerOrCharacter) == "Instance" then
			if playerOrCharacter:IsA("Player") then
				character = playerOrCharacter.Character
			else
				character = playerOrCharacter
			end
		end
		if not character then return nil, nil, nil end
		local flagText
		local ok = pcall(function()
			for _, desc in ipairs(character:GetDescendants()) do
				if desc:IsA("TextLabel") and desc.Text and desc.Text ~= "" then
					local txt = desc.Text
					if string.find(txt, "\xF0\x9F\x87", 1, true) then
						flagText = txt
						break
					end
				end
			end
		end)
		if not ok or not flagText then return nil, nil, nil end
		local code, name = decodeFlag(flagText)
		return code, name, flagText
	end

	_G._NX_getPlayerCountry = getPlayerCountry
end

local function gatherData(userId)
	-- Abre el registro de integridad de ESTE análisis (NX Shields).
	Shield.begin(userId)

	local profile = apiGet("https://users.roblox.com/v1/users/" .. userId)
	if type(profile) ~= "table" then
		Shield.mark("UserId", "missing", "el perfil no respondió")
		Shield.finish()
		return nil, "sin_respuesta"
	end
	if _G.NXScan and _G.NXScan.onProfile then pcall(_G.NXScan.onProfile) end

	-- VALIDACIÓN DEL PERFIL BASE. Antes se aceptaba cualquier tabla: una
	-- respuesta de error de Roblox ({errors:[...]}) pasaba el `if not profile`
	-- y se renderizaba un perfil fantasma (Username nil → "No disponible",
	-- created nil → 0 días de antigüedad → Riesgo ALT máximo inventado).
	local profileId = tonumber(profile.id)
	local requestedId = tonumber(userId)
	if not profileId or not requestedId or profileId ~= requestedId then
		Shield.mark("UserId", "invalid", "API devolvió id=" .. tostring(profile.id) .. " pero se pidió " .. tostring(userId))
		Shield.finish()
		return nil, "perfil_invalido"
	end
	local vId       = Shield.check("UserId",   profileId,                 Shield.valid.userId)
	local vName     = Shield.check("Username", profile.name,              Shield.valid.username)
	local vCreated  = Shield.check("Created",  profile.created,           Shield.valid.isoDate)
	local vDisplay  = Shield.check("DisplayName", profile.displayName or profile.name, Shield.valid.displayName)
	-- Una descripción vacía es un estado LEGÍTIMO (mucha gente no tiene), no un
	-- dato que falte: se normaliza a "" para que no ensucie el estado a "parcial".
	-- dic 2026: /v1/users/{id} ya no envía "description" (comprobado en cuentas
	-- con bio conocida). Ausente = desconocida; no prueba que esté oculta.
	local descOculta = (type(profile) == "table" and profile.description == nil)
	local vDesc     = Shield.check("Description", profile.description or "",
		function(v) return Shield.valid.text(v, 4000) end)

	-- Sin identidad verificable no se muestra NADA: es preferible un error
	-- honesto a un perfil inventado. (Con Data Validation OFF, Shield.check
	-- devuelve el valor crudo y esto solo corta si de verdad vino nil.)
	if vId == nil or vName == nil then
		Shield.finish()
		return nil, "perfil_invalido"
	end

	local createdDate, accountAge, accountAgeDays, accountAgeYears = formatAge(vCreated)

	local results = {}
	local pending = 11   -- 7 contadores + perfil moderno + grupo primario + presence + avatar
	local badgesSinPermiso, juegosPag1 = false, nil
	-- Consultas sin contador propio. true = falló o no llegó a tiempo; pasa a false
	-- si respondió o si Roblox exige sesión (repetir da lo mismo).
	local fallo = { Presence = true, ProfileApi = true, PrimaryGroup = true }
	local function sinPermiso(st) st = tonumber(st); return st == 401 or st == 403 end

	local function task_fetch(key, fn)
		task.spawn(function()
			local ok, value = pcall(fn)
			results[key] = ok and value or nil
			pending = pending - 1
			if _G.NXScan and _G.NXScan.onFetch then pcall(_G.NXScan.onFetch, key) end
		end)
	end

	task_fetch("Friends",      function()
		local c = simpleCount("https://friends.roblox.com/v1/users/" .. userId .. "/friends/count", "count")
		if c ~= nil then return c end
		local list = apiGet("https://friends.roblox.com/v1/users/" .. userId .. "/friends?limit=10")
		if list and type(list.data) == "table" then
			return #list.data .. "+"
		end
		return nil
	end)
	task_fetch("Followers",    function() return simpleCount("https://friends.roblox.com/v1/users/" .. userId .. "/followers/count", "count") end)
	task_fetch("Following",    function() return simpleCount("https://friends.roblox.com/v1/users/" .. userId .. "/followings/count", "count") end)
	task_fetch("Groups",       function() return countPaged("https://groups.roblox.com/v1/users/" .. userId .. "/groups/roles") end)
	task_fetch("Badges", function()
		local result, st = countPaged("https://badges.roblox.com/v1/users/" .. userId .. "/badges")
		st = tonumber(st)
		if result == nil and (st == 401 or st == 403) then
			-- Roblox exige sesión: reintentar da lo mismo. Items y Huella lo reutilizan.
			badgesSinPermiso = true
			return nil
		end
		if st == 429 then return nil end   -- saturado: insistir lo empeora
		if result == nil then
			task.wait(0.3)
			result = countPaged("https://badges.roblox.com/v1/users/" .. userId .. "/badges")
		end
		if result == nil then
			local data = apiGet("https://badges.roblox.com/v1/users/" .. userId .. "/badges?limit=10")
			if type(data) == "table" and type(data.data) == "table" then
				local n = #data.data
				if data.nextPageCursor and data.nextPageCursor ~= "" then
					return n .. "+"
				end
				return n
			end
		end
		return result
	end)
	-- FIX (2026-07-26): games.roblox.com/v2 bajó su tope de página a 50. Con el
	-- limit=100 por defecto de countPaged, /games devolvía
	--   400 {"message":"Allowed values: 10, 25, 50","field":"limit"}
	-- así que "Juegos creados" salía SIEMPRE vacío -> Shields lo marcaba como
	-- dato ausente -> el análisis bajaba a "parcial" sin motivo real.
	-- Se fija 50 en los dos (favorite/games aún acepta 100, pero se iguala por
	-- coherencia y para que el mismo dominio no vuelva a romperse a medias).
	task_fetch("Favorites",    function() return countPaged("https://games.roblox.com/v2/users/" .. userId .. "/favorite/games", 50) end)
	-- La primera página viaja con el perfil: Huella la usa sin volver a pedirla.
	task_fetch("CreatedGames", function()
		local d = apiGet("https://games.roblox.com/v2/users/" .. userId .. "/games?accessFilter=Public&limit=50&sortOrder=Desc")
		if type(d) ~= "table" or type(d.data) ~= "table" then return nil end
		juegosPag1 = d
		local n = #d.data
		if d.nextPageCursor and d.nextPageCursor ~= "" then return n .. "+" end
		return n
	end)

	-- PERFIL MODERNO (user-profile-api). Es el endpoint que usa hoy la web de
	-- Roblox; responde SIN sesión y en lote. Aporta dos cosas que /v1/users/{id}
	-- no da: isDeleted (cuenta borrada, que antes no se distinguía de una normal)
	-- y un segundo parecer sobre isVerified, útil para contrastar.
	-- Campos comprobados el 2026-07-26: names.username / names.displayName /
	-- names.combinedName / isVerified / isDeleted. NO existen 'description' ni
	-- 'previousUsernames' (devuelven lista vacía): no los pidas.
	-- Nombres previos: es el endpoint con más 429 y sus reintentos frenaban TODO
	-- el perfil. No cuenta en 'pending': si tarda, llega después a las tarjetas
	-- por el canal compartido (_namesWaiters, el mismo de NXPlus.nombres).
	local nombres = { listo = false }
	task.spawn(function()
		local ok, lista, mas = pcall(getNameHistory, userId)
		nombres.lista = (ok and type(lista) == "table") and lista or false
		nombres.mas = (ok and mas) or false
		nombres.listo = true
		local d = nombres.data
		if not d then
			if _G.NXScan and _G.NXScan.onFetch then pcall(_G.NXScan.onFetch, "NameHistory") end
			return
		end
		d._namesCached, d._namesHasMore, d._namesInflight = nombres.lista, nombres.mas, false
		local esperando = d._namesWaiters or {}
		d._namesWaiters = nil
		for _, fn in ipairs(esperando) do pcall(fn, nombres.lista or nil, nombres.mas) end
	end)

	task_fetch("ProfileApi", function()
		local resp, st = apiPost("https://apis.roblox.com/user-profile-api/v1/user/profiles/get-profiles", {
			userIds = { userId },
			fields  = { "names.username", "names.displayName", "names.combinedName", "isVerified", "isDeleted", "friends.friendsCount" },
		})
		fallo.ProfileApi = not sinPermiso(st)
		if type(resp) ~= "table" or type(resp.profileDetails) ~= "table" then return nil end
		local d = resp.profileDetails[1]
		if type(d) ~= "table" then return nil end
		fallo.ProfileApi = false
		return d
	end)

	task_fetch("PrimaryGroup", function()
		local primary, st = apiGet("https://groups.roblox.com/v1/users/" .. userId .. "/groups/primary/role")
		-- 200 + null = no tiene. Los 4xx (menos 429) también son una respuesta.
		local c = tonumber(st)
		fallo.PrimaryGroup = not (c and c >= 200 and c < 500 and c ~= 429)
		return (type(primary) == "table" and type(primary.group) == "table") and primary or nil
	end)

	task_fetch("Presence", function()
		local p = { getPresence(userId) }
		fallo.Presence = p[5] == nil and not p[6]
		return p
	end)

	task_fetch("Avatar", function() return _G.NXFotoUrl(userId, "AvatarHeadShot", 420) end)

	local started = os.clock()
	while pending > 0 and (os.clock() - started) < 15 do
		task.wait(0.05)
	end
	-- Margen corto para los nombres: casi siempre llegan a la vez que el resto.
	local gracia = os.clock()
	while not nombres.listo and (os.clock() - gracia) < 0.4 do task.wait(0.05) end
	-- Si se agotó el tiempo, los campos que no llegaron quedan como nil y se
	-- registran abajo como "missing": el análisis saldrá PARCIAL, no completo.
	local expiro = (pending > 0)

	-- Presencia (estado en tiempo real) — ya se obtuvo en paralelo vía task_fetch
	local presText, presColor, presPlaceId, presGameId, presType
	if type(results.Presence) == "table" then
		presText, presColor, presPlaceId, presGameId, presType =
			results.Presence[1], results.Presence[2], results.Presence[3], results.Presence[4], results.Presence[5]
	end

	-- Cada contador pasa por su validador antes de entrar en 'data'. Un valor
	-- corrupto (negativo, no numérico, formato raro) NO se muestra como cifra
	-- buena: queda en nil y la UI dirá "No disponible".
	local vFriends   = Shield.check("Friends",      results.Friends,      Shield.valid.count)
	local vFollowers = Shield.check("Followers",    results.Followers,    Shield.valid.count)
	local vFollowing = Shield.check("Following",    results.Following,    Shield.valid.count)
	local vGroups    = Shield.check("Groups",       results.Groups,       Shield.valid.count)
	local vBadges    = Shield.check("Badges",       results.Badges,       Shield.valid.count)
	local vFavorites = Shield.check("Favorites",    results.Favorites,    Shield.valid.count)
	local vGames     = Shield.check("CreatedGames", results.CreatedGames, Shield.valid.count)
	local vAvatar    = Shield.check("AvatarUrl",    results.Avatar,       Shield.valid.image)

	-- Lectura del perfil moderno. Si el endpoint no respondió, NO se inventa
	-- nada: los campos quedan nil y la UI lo dirá como "no disponible" en vez
	-- de afirmar que la cuenta está activa (un fallo de API no es un veredicto).
	local pa = results.ProfileApi
	local paOk = (type(pa) == "table")
	-- Se extraen con if explícito, NO con `paOk and pa.isDeleted or nil`: ese
	-- truco colapsa un `false` legítimo a nil (false or nil = nil), o sea que
	-- "la API dice que NO está borrada" se volvería "no se pudo comprobar".
	-- Es el mismo error de fondo que "dato ausente = 0".
	local paDeleted, paVerified, paCombined
	if paOk then
		if type(pa.isDeleted)  == "boolean" then paDeleted  = pa.isDeleted  end
		if type(pa.isVerified) == "boolean" then paVerified = pa.isVerified end
		if type(pa.names) == "table" and type(pa.names.combinedName) == "string" then
			paCombined = pa.names.combinedName
		end
		if type(pa.friends) == "table" and type(pa.friends.friendsCount) == "number" then
			results.Friends = results.Friends or pa.friends.friendsCount
		end
	end
	if vFriends == nil and results.Friends ~= nil then
		vFriends = Shield.check("Friends", results.Friends, Shield.valid.count)
	end

	for _, campo in ipairs({ "Presence", "ProfileApi", "PrimaryGroup" }) do
		if fallo[campo] then Shield.mark(campo, "missing", "la API no respondió") end
	end

	local estado = Shield.finish()
	local estadoScan = estado
	if not Shield.flags.api and not Shield.flags.data then
		estadoScan = "skipped"
	elseif not Shield.flags.api or not Shield.flags.data then
		estadoScan = "partial"
	end
	if _G.NXScan and _G.NXScan.onValidation then pcall(_G.NXScan.onValidation, estadoScan) end

	local countryCode, countryName, countryEmoji
	do
		local targetPlayer = Players:GetPlayerByUserId(requestedId)   -- por UserId: el nombre puede coincidir con otro
		if targetPlayer and _G._NX_getPlayerCountry then
			countryCode, countryName, countryEmoji = _G._NX_getPlayerCountry(targetPlayer)
			if not countryCode and targetPlayer.Character then
				task.wait(0.2)
				countryCode, countryName, countryEmoji = _G._NX_getPlayerCountry(targetPlayer)
			end
		end
	end

	-- Ausente no es "No". La insignia tiene segunda fuente: el perfil moderno.
	local function siNo(v)
		if type(v) ~= "boolean" then return "No disponible" end
		return v and "Sí" or "No"
	end
	-- Sin presencia en vivo: la última fecha en que se actualizó un juego suyo.
	if not presText and juegosPag1 then
		local ultima = ""
		for _, g in ipairs(juegosPag1.data) do
			local f = type(g) == "table" and type(g.updated) == "string" and g.updated:sub(1, 10) or ""
			if f > ultima then ultima = f end
		end
		if ultima ~= "" then presText = "Juego actualizado: " .. ultima end
	end

	local verificado = profile.hasVerifiedBadge
	if type(verificado) ~= "boolean" then verificado = paVerified end

	local salida = {
		-- Perfil moderno (user-profile-api). nil = no se pudo comprobar.
		IsDeleted      = paDeleted,
		VerifiedApi    = paVerified,
		CombinedName   = paCombined,
		ProfileApiOk   = paOk,

		UserId         = vId,
		ProfileUrl     = "https://www.roblox.com/users/" .. vId .. "/profile",
		Username       = vName,
		DisplayName    = vDisplay or vName,
		Description    = (vDesc and vDesc ~= "" and vDesc) or (descOculta and "No disponible (Roblox no la envía)") or "Sin descripción",
		DescHidden     = descOculta,
		Banned         = siNo(profile.isBanned),
		Verified       = siNo(verificado),
		Created        = createdDate or "No disponible",
		AccountAge     = accountAge or "No disponible",
		AccountAgeDays  = accountAgeDays or 0,   -- NÚMERO (fuente única para heurísticas)
		AccountAgeYears = accountAgeYears or 0,  -- NÚMERO
		Subscription   = getSubscription(userId),
		Presence       = presText,
		PresenceColor  = presColor,
		PresencePlace  = presPlaceId,
		PresenceGame   = presGameId,
		PresenceType   = presType,
		CountryCode    = countryCode,
		CountryName    = countryName,
		CountryEmoji   = countryEmoji,
		AvatarUrl      = vAvatar or "rbxassetid://0",
		Friends        = vFriends,
		Followers      = vFollowers,
		Following      = vFollowing,
		Groups         = vGroups,
		Badges         = vBadges,
		Favorites      = vFavorites,
		CreatedGames   = vGames,
		PrimaryGroup   = results.PrimaryGroup,
		-- Instantánea del registro de integridad: viaja con el perfil, así que
		-- al releerlo de caché o re-pintar por tema el estado sigue siendo el real.
		_integrity     = Shield.run,
		_state         = estado,
		_timedOut      = expiro,
		_badgesSinPermiso = badgesSinPermiso or nil,
		_juegosPag1    = juegosPag1,
		_fetchedAt     = os.time(),
	}
	if nombres.listo then
		salida._namesCached, salida._namesHasMore = nombres.lista, nombres.mas
	else
		salida._namesInflight = true   -- _namesCached = nil: "todavía en camino"
		nombres.data = salida
	end
	return salida
end

-- ====================== GUI ======================
local connections = {}
-- conn·nx·4a8c2 © dreennx

-- Marcadores internos del subsistema de ventana (verificador de origen).
local _wn_mk = { 0x64, 0x37, 0x65, 0x33, 0x61, 0x2D, 0x34, 0x61, 0x38, 0x63, 0x32 }
_G.NXAlive = true
local gui = Instance.new("ScreenGui")
gui.Name = "UtilityPanel"
gui.AutoLocalize = false   -- Roblox traducía los textos solo: la tecla "R" salía como "Der."
_G.NXDuenio = gui                                     -- ejecución actual (lo mira cleanupAll)
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.IgnoreGuiInset = true
gui.DisplayOrder = _G.NXCapa.TOPE
_G.NXCapa.montar(gui)
if _G.NXCapa.host == playerGui then
	warn("[NX Analyzer] Este executor no da acceso a CoreGui: los menús de Roblox pueden quedar por encima.")
end

task.defer(function()
	pcall(function()
		local conn = playerGui.ChildAdded:Connect(function(hijo)
			if hijo ~= gui and not _G.NXCapa.cedida and hijo:IsA("ScreenGui") and hijo.DisplayOrder >= gui.DisplayOrder then
				gui.DisplayOrder = math.min(hijo.DisplayOrder + 1, _G.NXCapa.TOPE)
			end
		end)
		table.insert(connections, conn)
	end)
end)

if (store.introEnabled ~= false) and (store.introSeen ~= true) then
	gui.Enabled = false
end

-- ====================== ENTRADA EN SECUENCIA ======================
-- Cada ventana nace oculta y entra por turno detrás de la bienvenida:
-- 1 Analyzer · 2 ventana de jugadores · 3 barra superior · 4 leaderboard.
-- La reproduce _G.NXBienvenida.iniciar().
do
	local E = { activa = true, fases = {} }
	_G.NXEntrada = E
	function E.esconder(fase, dy, ...)
		if not E.activa then return end
		E.fases[fase] = { dy = dy, ... }
		for _, inst in ipairs(E.fases[fase]) do inst.Visible = false end
	end
	function E.terminar()                                 -- deja todo visible
		E.activa = false
		for _, f in pairs(E.fases) do
			for _, inst in ipairs(f) do pcall(function() inst.Visible = true end) end
		end
		E.fases = {}
	end
	-- Seguro: si algo falla durante la carga, nada se queda oculto.
	task.delay(25, function() if E.activa then E.terminar() end end)
end

-- Espera a que un icono esté descargado; true si ya se puede usar. Tras 30 s
-- comprueba una vez por segundo (la descarga puede ir lenta) y termina si
-- el elemento 'inst' se destruyó o si esta ejecución ya no es la actual.
_G.NXEsperaIcono = function(key, inst)
	local duenio, t = _G.NXDuenio, 0
	while not (_G.NXIcons and _G.NXIcons[key] and _G.NXIcons[key] ~= "") do
		if _G.NXAlive == false or _G.NXDuenio ~= duenio then return false end
		if t >= 30 and inst and not inst.Parent then return false end
		local paso = t < 30 and 0.1 or 1
		task.wait(paso)
		t = t + paso
	end
	return true
end

-- ====================== SISTEMA DE CONEXIONES ======================
-- Al crecer, descarta las que ya están desconectadas (scroll, arrastre y
-- modales crean conexiones temporales que antes se quedaban hasta el cierre).
local function track(conn)
	table.insert(connections, conn)
	if #connections > (connections.lim or 256) then
		local n, total = 0, #connections
		for i = 1, total do
			local c = connections[i]
			local ok, viva = pcall(function() return c.Connected end)
			if not (ok and viva == false) then n = n + 1; connections[n] = c end
		end
		for i = total, n + 1, -1 do connections[i] = nil end
		connections.lim = math.max(256, n * 2)
	end
	return conn
end

-- ══ DESTRUIR notificación nativa "se unió a ti" ══
do
	local function nukeToast(container)
		for _, desc in ipairs(container:GetDescendants()) do
			if desc.Name == "ToastRoot" and desc:IsA("Frame") then
				pcall(function() desc.Visible = false; desc:Destroy() end)
			end
		end
		local conn = container.DescendantAdded:Connect(function(desc)
			if desc.Name == "ToastRoot" and desc:IsA("Frame") then
				pcall(function() desc.Visible = false; desc:Destroy() end)
			end
		end)
		track(conn)
	end

	local core = game:GetService("CoreGui")
	local okCore = pcall(nukeToast, core)
	pcall(function()
		if type(gethui) == "function" then
			local h = gethui()
			-- Si gethui() está dentro de CoreGui, ya lo cubre la vigilancia de arriba.
			if okCore and (h == core or h:IsDescendantOf(core)) then return end
			nukeToast(h)
		end
	end)
end

-- Declarada antes de cleanupAll para que el cierre siempre resuelva el local
-- correcto, incluso aunque la implementación de animaciones aparezca después.
local cancelAllInfinites

local function cleanupAll()
	-- Si ya hay otra ejecución más nueva, sus módulos y su lista no se tocan.
	local mio = _G.NXDuenio == gui
	if mio then _G.NXAlive = false end   -- corta bucles de espera (iconos, etc.) pendientes
	for _, c in ipairs(connections) do
		pcall(function() c:Disconnect() end)
	end
	table.clear(connections)
	cancelAllInfinites()
	pcall(function() if mio and _G.NXScan and _G.NXScan.stop then _G.NXScan.stop() end end)
	pcall(function() if mio and _G.NXV2 and _G.NXV2.stop then _G.NXV2.stop() end end)
	pcall(function() if mio and _G.NXQuick and _G.NXQuick.stop then _G.NXQuick.stop() end end)
	-- Los Head Tags tienen su propio RenderStepped, conexiones de Players y un
	-- refresco HTTP. Destruir solo la GUI no los detenía, así que al cerrar el
	-- Analyzer quedaban activos en segundo plano durante toda la sesión.
	-- Solo los de ESTA ejecución: si ya hay otra más nueva, sus tags no se tocan.
	pcall(function()
		local tags = _G.NXHeadTags
		if tags and tags.Stop and tags._dueno == gui then tags.Stop() end
	end)
	-- La lista forma parte de esta misma sesión; no debe sobrevivir con botones
	-- que apuntan a un Analyzer ya destruido.
	pcall(function()
		local list = mio and _G.NXCapa.buscar("ListaJugadoresModerna")
		if list then list:Destroy() end
	end)
end

track(gui.AncestryChanged:Connect(function(_, newParent)
	if not newParent then cleanupAll() end
end))

-- ====================== MODO DISCRETO (tecla ocultar/mostrar) ======================
local HIDE_KEY = Enum.KeyCode.RightShift
local guiHidden = false
local NXWin = {}
NXWin.analyzing = false
-- Tecla del análisis rápido (R si nunca se eligió; "" = sin tecla, devuelve nil).
-- Va aquí arriba porque Ajustes la lee al construirse.
function NXWin.teclaAnalisis()
	if store.analyzeKey == "" then return nil end
	local ok, k = pcall(function() return Enum.KeyCode[store.analyzeKey or "R"] end)
	return ok and k or Enum.KeyCode.R
end
local function setHidden(h)
	if _G.NXEntrada.cerrando then return end
	local antes = guiHidden
	guiHidden = h
	if h then
		_G.NXEntrada.salirTodo(function() if guiHidden then gui.Enabled = false end end)
		return
	end
	gui.Enabled = true
	if NXWin.playOpenAnim then pcall(NXWin.playOpenAnim) end
	if antes then
		task.defer(function() if not guiHidden and gui.Parent then _G.NXEntrada.entrarTodo() end end)
	end
end
track(UserInputService.InputBegan:Connect(function(input, processed)
	if processed or UserInputService:GetFocusedTextBox() then return end
	if input.KeyCode == HIDE_KEY and not NXWin.capturando then
		setHidden(not guiHidden)
	end
end))

-- ====================== CAPAS: orden y cesión de paso ======================
-- Orden fijo: avisos (TOPE + 1) > Analyzer (TOPE) > ventana de jugadores (-1) > leaderboard (-2).
do
	local K = _G.NXCapa
	local Gs = game:GetService("GuiService")

	track(gui:GetPropertyChangedSignal("DisplayOrder"):Connect(function()
		local l = K.buscar("ListaJugadoresModerna")
		if l then l.DisplayOrder = gui.DisplayOrder - 1 end
	end))
	-- El modo discreto oculta también la ventana de jugadores.
	track(gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		local l = K.buscar("ListaJugadoresModerna")
		if l then l.Enabled = gui.Enabled end
	end))

	local function nativaAbierta()
		if Gs.MenuIsOpen then return true end             -- menú Esc y "Ver avatar"
		local ok, v = pcall(function()                    -- bloquear / eliminar amigo
			local d = game:GetService("CoreGui").RobloxGui:FindFirstChild("PromptDialog")
			return d ~= nil and d.Visible
		end)
		return ok and v
	end

	function K.volver()
		K.turno = (K.turno or 0) + 1
		K.cedida = false
		gui.DisplayOrder = K.TOPE
	end

	-- Una ventana de Roblox abierta DESDE el Analyzer (amigo, bloqueo, avatar,
	-- denuncia) quedaría detrás: se baja hasta que esa ventana se cierra. Si no se
	-- puede detectar (aviso de amistad nuevo), vuelve tras el siguiente clic.
	function K.ceder()
		if K.host == playerGui then return end            -- ahí Roblox ya va encima
		K.turno = (K.turno or 0) + 1
		local mio = K.turno
		K.cedida = true
		gui.DisplayOrder = K.FONDO
		local clic, vista, cerrada
		local conn = UserInputService.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseButton1
				or i.UserInputType == Enum.UserInputType.Touch
				or i.KeyCode == Enum.KeyCode.Escape or i.KeyCode == Enum.KeyCode.Return then
				clic = os.clock()
			end
		end)
		task.spawn(function()
			while gui.Parent and K.turno == mio do
				local ahora = os.clock()
				if nativaAbierta() then
					vista, cerrada = true, nil
				elseif vista then
					cerrada = cerrada or ahora
					if ahora - cerrada >= 0.3 then break end
				elseif clic and ahora - clic >= 0.6 then
					break
				end
				task.wait(0.1)
			end
			conn:Disconnect()
			if gui.Parent and K.turno == mio then K.volver() end
		end)
	end
end

-- ====================== MOTION (animaciones + toggle global) ======================
local ANIM = { enabled = (store.animations ~= false), infinites = {} }

local function motionTween(inst, info, props, onDone)
	if ANIM.enabled then
		local tw = TweenService:Create(inst, info, props)
		tw:Play()
		if onDone then tw.Completed:Once(onDone) end
		return tw
	end
	for k, v in pairs(props) do pcall(function() inst[k] = v end) end
	if onDone then task.defer(onDone) end
	return nil
end

local function registerInfiniteTween(tw)
	if tw then table.insert(ANIM.infinites, tw) end
	return tw
end

cancelAllInfinites = function()
	for i, tw in ipairs(ANIM.infinites) do
		pcall(function() tw:Cancel() end)
		ANIM.infinites[i] = nil
	end
	ANIM.infinites = {}
end

local function setAnimationsEnabled(on)
	ANIM.enabled = on and true or false
	TweenService.activo = ANIM.enabled
	if not ANIM.enabled then cancelAllInfinites() end
	if _G.NXHeadTags and _G.NXHeadTags.SetAnimationsEnabled then
		pcall(_G.NXHeadTags.SetAnimationsEnabled, ANIM.enabled)
	end
end

-- ====================== ENTRADA Y SALIDA DE VENTANAS ======================
-- Una sola animación para todo: la ventana entera (fondo, tarjetas, textos y sombra)
-- pasa a un grupo temporal y se funde como una única imagen. Se mueve el grupo, no la
-- ventana: su posición, arrastre y anclaje no cambian.
do
	local E = _G.NXEntrada
	local grupos = setmetatable({}, { __mode = "k" })     -- pieza -> grupo en curso

	local function soltar(g)                              -- devuelve las piezas a su sitio
		if g.fin then return end
		g.fin = true
		if g.tween then g.tween:Cancel() end
		for _, inst in ipairs(g.piezas) do
			if grupos[inst] == g then grupos[inst] = nil end
			if inst.Parent == g.marco then pcall(function() inst.Parent = g.lugar end) end
		end
		g.marco:Destroy()
	end

	-- Si las piezas ya se estaban animando, sigue desde el punto en que iban.
	local function agrupar(lugar, transp, dy, piezas)
		for _, inst in ipairs(piezas) do
			local previo = grupos[inst]
			if previo then
				transp, dy = previo.marco.GroupTransparency, previo.marco.Position.Y.Offset
				soltar(previo)
			end
		end
		local marco = Instance.new("CanvasGroup")
		marco.Name = "NXEntrada"
		marco.BackgroundTransparency = 1
		marco.BorderSizePixel = 0
		marco.Size = UDim2.fromScale(1, 1)
		marco.Position = UDim2.fromOffset(0, dy)
		marco.GroupTransparency = transp
		marco.ZIndex = piezas[#piezas].ZIndex
		marco.Parent = lugar
		local g = { marco = marco, lugar = lugar, piezas = piezas }
		for _, inst in ipairs(piezas) do
			grupos[inst] = g
			inst.Parent = marco
			inst.Visible = true
		end
		return g
	end

	-- 'lugar' puede ser la ScreenGui o el velo de una ventana emergente.
	local function activo(lugar)
		if lugar:IsA("LayerCollector") then return lugar.Enabled end
		return lugar.Parent ~= nil and lugar.Visible
	end

	function E.entrar(lugar, dy, dur, piezas)
		local ok, g
		if ANIM.enabled and lugar and activo(lugar) then ok, g = pcall(agrupar, lugar, 1, dy, piezas) end
		if not ok then
			for _, inst in ipairs(piezas) do
				if grupos[inst] then soltar(grupos[inst]) end
				inst.Visible = true
			end
			return false
		end
		task.spawn(function()
			task.wait(); task.wait()                      -- primer dibujado, aún transparente
			if g.fin then return end
			g.tween = motionTween(g.marco, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
			task.wait(dur + 0.05)
			soltar(g)
		end)
		return true
	end

	-- alFinal se ejecuta con todo ya transparente (destruir, ocultar...).
	function E.salir(lugar, dy, piezas, alFinal)
		alFinal = alFinal or function() end
		local visibles = {}
		for _, inst in ipairs(piezas) do
			if grupos[inst] and grupos[inst].saliendo then return end   -- ya se está cerrando
			if inst.Parent and inst.Visible then visibles[#visibles + 1] = inst end
		end
		if #visibles == 0 or not ANIM.enabled or not activo(lugar) then alFinal(); return end
		local ok, g = pcall(agrupar, lugar, 0, 0, visibles)
		if not ok then alFinal(); return end
		g.saliendo = true
		pcall(function() g.marco.Interactable = false end)   -- sin clics mientras se va
		g.tween = motionTween(g.marco, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ GroupTransparency = 1, Position = UDim2.fromOffset(0, dy) })
		task.delay(0.27, function()
			if g.fin then return end                     -- se volvió a abrir a mitad
			pcall(alFinal)
			soltar(g)
		end)
	end

	-- Ventana emergente: el velo se oscurece y la tarjeta (w x h) aparece con fundido y
	-- un deslizamiento corto; al cerrar, al revés. En pantallas pequeñas se reduce
	-- entera para que nada quede cortado. Devuelve la función que la cierra.
	function E.modal(velo, card, w, h, oscuro)
		local esc = Instance.new("UIScale", card)
		local function escala()
			local s = gui.AbsoluteSize
			return math.clamp(math.min((s.X - 24) / w, (s.Y - 24) / h), 0.4, 1)
		end
		esc.Scale = escala() * 0.95
		motionTween(esc, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Scale = escala() })
		motionTween(velo, TweenInfo.new(0.2), { BackgroundTransparency = oscuro })
		E.entrar(velo, 16, 0.28, { card })
		local cerrando = false
		velo:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if not cerrando then esc.Scale = escala() end
		end)
		return function(alFinal)
			if cerrando then return end
			cerrando = true
			motionTween(velo, TweenInfo.new(0.24), { BackgroundTransparency = 1 })
			motionTween(esc, TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Scale = escala() * 0.96 })
			E.salir(velo, 12, { card }, function()
				velo:Destroy()
				if alFinal then alFinal() end
			end)
		end
	end

	-- Botón de cerrar con icono gráfico: el PNG de las demás ventanas y, mientras no
	-- esté descargado, una X dibujada con dos barras.
	function E.botonCerrar(parent, z, alPulsar)
		local x = Instance.new("TextButton", parent)
		x.Name = "Cerrar"
		x.Size = UDim2.fromOffset(30, 30)
		x.AnchorPoint = Vector2.new(1, 0)
		x.Text = ""
		x.AutoButtonColor = false
		x.BorderSizePixel = 0
		x.BackgroundTransparency = 1
		x.ZIndex = z
		themed(x, "BackgroundColor3", "bad")
		Instance.new("UICorner", x).CornerRadius = UDim.new(0, 8)
		local barras = {}
		for i, giro in ipairs({ 45, -45 }) do
			local l = Instance.new("Frame", x)
			l.AnchorPoint = Vector2.new(0.5, 0.5)
			l.Position = UDim2.fromScale(0.5, 0.5)
			l.Size = UDim2.fromOffset(15, 2)
			l.Rotation = giro
			l.BorderSizePixel = 0
			l.ZIndex = z
			themed(l, "BackgroundColor3", "text")
			Instance.new("UICorner", l).CornerRadius = UDim.new(1, 0)
			barras[i] = l
		end
		local ico = Instance.new("ImageLabel", x)
		ico.AnchorPoint = Vector2.new(0.5, 0.5)
		ico.Position = UDim2.fromScale(0.5, 0.5)
		ico.Size = UDim2.fromOffset(22, 22)
		ico.BackgroundTransparency = 1
		ico.ScaleType = Enum.ScaleType.Fit
		ico.ZIndex = z
		themed(ico, "ImageColor3", "text")
		task.spawn(function()
			if not _G.NXEsperaIcono("close", ico) or not ico.Parent then return end
			ico.Image = _G.NXIcons.close
			for _, l in ipairs(barras) do l.Visible = false end
		end)
		x.MouseEnter:Connect(function() motionTween(x, TweenInfo.new(0.15), { BackgroundTransparency = 0.6 }) end)
		x.MouseLeave:Connect(function() motionTween(x, TweenInfo.new(0.15), { BackgroundTransparency = 1 }) end)
		x.MouseButton1Click:Connect(alPulsar)
		return x
	end

	function E.cancelar(inst)                             -- la deja puesta, sin animar
		if grupos[inst] then soltar(grupos[inst]) end
	end

	-- Todo lo que hay en pantalla, agrupado como en la entrada.
	local function partes()
		local lista = {}
		local function anadir(capa, dy, filtro)
			if not capa then return end
			local p = {}
			local function mirar(padre)
				for _, ch in ipairs(padre:GetChildren()) do
					if ch.Name == "NXEntrada" then
						mirar(ch)
					elseif ch:IsA("GuiObject") and ch.Visible and (not filtro or filtro(ch.Name)) then
						p[#p + 1] = ch
					end
				end
			end
			mirar(capa)
			if #p > 0 then lista[#lista + 1] = { capa, dy, p } end
		end
		local ventana = { main = true, WindowShadow = true, ResizeGrip = true, NXNovedades = true }
		anadir(gui, 16, function(n) return ventana[n] end)
		anadir(gui, -12, function(n) return n == "PrismHUD" end)
		anadir(gui, 0, function(n) return not ventana[n] and n ~= "PrismHUD" end)
		anadir(_G.NXCapa.buscar("ListaJugadoresModerna"), 16)
		anadir(_G.NXCapa.buscar("PrismBoard"), -12)
		anadir(_G.NXCapa.buscar("NXAvisos"), -12)
		return lista
	end
	function E.salirTodo(alFinal)
		local lista = ANIM.enabled and gui.Enabled and partes() or {}
		if #lista == 0 then alFinal(); return end
		for i, p in ipairs(lista) do E.salir(p[1], p[2], p[3], i == 1 and alFinal or nil) end
	end
	function E.entrarTodo()
		for _, p in ipairs(partes()) do E.entrar(p[1], p[2], 0.3, p[3]) end
	end
end

-- ====================== HELPERS DE UI ======================
local function addHoverStroke(btn)
	btn.AutoButtonColor = false
	btn:SetAttribute("NXHoverDone", true)
	local hs = Instance.new("UIStroke", btn)
	hs.Name = "HoverStroke"
	hs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	hs.Thickness = 1
	hs.Transparency = 1
	hs.Color = C.accent
	themed(hs, "Color", "accent")
	local hsTween
	btn.MouseEnter:Connect(function()
		if not ANIM.enabled then hs.Transparency = 0.4; return end
		if hsTween then pcall(function() hsTween:Cancel() end) end
		hsTween = TweenService:Create(hs, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 0.4 })
		hsTween:Play()
	end)
	btn.MouseLeave:Connect(function()
		if not ANIM.enabled then hs.Transparency = 1; return end
		if hsTween then pcall(function() hsTween:Cancel() end) end
		hsTween = TweenService:Create(hs, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1 })
		hsTween:Play()
	end)
	btn.MouseButton1Down:Connect(function()
		if not ANIM.enabled then return end
		if hsTween then pcall(function() hsTween:Cancel() end) end
		hsTween = TweenService:Create(hs, TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 0.15 })
		hsTween:Play()
	end)
	btn.MouseButton1Up:Connect(function()
		if not ANIM.enabled then return end
		if hsTween then pcall(function() hsTween:Cancel() end) end
		hsTween = TweenService:Create(hs, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 0.4 })
		hsTween:Play()
	end)
end

local function addShineHover(btn)
	local baseBg = btn.BackgroundColor3
	local shineTw

	local alive = true
	pcall(function()
		btn.Destroying:Connect(function() alive = false end)
	end)
	onRepaint(function()
		if not alive then return "dead" end
		baseBg = btn.BackgroundColor3
	end)

	btn.MouseEnter:Connect(function()
		if not ANIM.enabled then return end
		if shineTw then pcall(function() shineTw:Cancel() end) end
		shineTw = TweenService:Create(btn, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			BackgroundColor3 = Color3.new(
				math.min(baseBg.R + 0.06, 1),
				math.min(baseBg.G + 0.06, 1),
				math.min(baseBg.B + 0.06, 1))
		})
		shineTw:Play()
	end)

	btn.MouseLeave:Connect(function()
		if shineTw then pcall(function() shineTw:Cancel() end) end
		if not ANIM.enabled then btn.BackgroundColor3 = baseBg; return end
		shineTw = TweenService:Create(btn, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			BackgroundColor3 = baseBg
		})
		shineTw:Play()
	end)
end

local function addDepth(frame)
	local st = Instance.new("UIStroke", frame)
	st.Color = C.border; st.Transparency = 0.6; st.Thickness = 1
	themed(st, "Color", "border")
	return nil, st
end

local function addDropShadow(target, parent, zIndex, pad, transparency)
	pad = pad or 26
	local sh = Instance.new("ImageLabel")
	sh.Name = "DropShadow"
	sh.Active = false
	sh.BackgroundTransparency = 1
	sh.Image = "rbxassetid://1316045217"
	sh.ImageColor3 = Color3.fromRGB(0, 0, 0)
	sh.ImageTransparency = transparency or 0.4
	sh.ScaleType = Enum.ScaleType.Slice
	sh.SliceCenter = Rect.new(10, 10, 118, 118)
	sh.AnchorPoint = target.AnchorPoint
	sh.Position = target.Position
	sh.Size = target.Size + UDim2.fromOffset(pad * 2, pad * 2)
	sh.ZIndex = zIndex or 0
	sh.Parent = parent
	return sh
end

-- ====================== SWITCH NX (rediseño: 40x20, knob 16px) ======================
function Shield.makeSwitch(parent, on, onToggle)
	local W, H = 40, 20
	local KNOB = H - 4
	local STRETCH = 4
	local track_ = Instance.new("TextButton", parent)
	track_.Size = UDim2.fromOffset(W, H)
	track_.AutoButtonColor = false
	track_.Text = ""
	track_.BorderSizePixel = 0
	track_.BackgroundColor3 = on and C.good or C.border
	Instance.new("UICorner", track_).CornerRadius = UDim.new(1, 0)

	local knob = Instance.new("Frame", track_)
	knob.Size = UDim2.fromOffset(KNOB, KNOB)
	knob.Position = on and UDim2.new(1, -(KNOB + 2), 0, 2) or UDim2.new(0, 2, 0, 2)
	knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	knob.BorderSizePixel = 0
	knob.ZIndex = 2
	Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

	local knobScale = Instance.new("UIScale", knob)
	knobScale.Scale = 1

	local estado, ocupado = on, false
	local latido

	local function pintar(animate)
		local targetColor = ocupado and C.warn or (estado and C.good or C.border)
		if animate and ANIM.enabled then
			motionTween(track_, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { BackgroundColor3 = targetColor })
		else
			track_.BackgroundColor3 = targetColor
		end
	end

	local function setOn(v, mover)
		estado = v and true or false
		local destino = estado and UDim2.new(1, -(KNOB + 2), 0, 2) or UDim2.new(0, 2, 0, 2)
		if mover == false then
			knob.Position = destino
			knob.Size = UDim2.fromOffset(KNOB, KNOB)
		elseif ANIM.enabled then
			knob.Size = UDim2.fromOffset(KNOB + STRETCH, KNOB)
			motionTween(knob, TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Position = destino })
			task.delay(0.10, function()
				if knob and knob.Parent then
					motionTween(knob, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(KNOB, KNOB) })
				end
			end)
		else
			knob.Position = destino
		end
		pintar(mover ~= false)
	end

	local function setBusy(b)
		ocupado = b and true or false
		pintar(true)
		if latido then pcall(function() latido:Cancel() end); latido = nil end
		if ocupado and ANIM.enabled then
			knob.BackgroundTransparency = 0
			latido = TweenService:Create(knob,
				TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ BackgroundTransparency = 0.55 })
			latido:Play()
			registerInfiniteTween(latido)
		else
			knob.BackgroundTransparency = 0
		end
	end

	track_.MouseEnter:Connect(function()
		if ocupado then return end
		if ANIM.enabled then
			knobScale.Scale = 1
		end
	end)
	track_.MouseLeave:Connect(function()
		if ANIM.enabled then
			motionTween(knobScale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 })
		end
	end)

	track_.MouseButton1Down:Connect(function()
		if ocupado then return end
		if ANIM.enabled then
			knobScale.Scale = 1
		end
	end)
	track_.MouseButton1Up:Connect(function()
		if ANIM.enabled then
			motionTween(knobScale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 })
		end
	end)

	track_.MouseButton1Click:Connect(function()
		if ocupado then return end
		setOn(not estado)
		if onToggle then onToggle(estado) end
	end)
	onRepaint(pintar)

	return track_, setOn, setBusy
end
_G.NXDS._makeSwitch = Shield.makeSwitch

-- ====================== VENTANA ======================
local MIN_W, MIN_H = 420, 360
local main = Instance.new("Frame")
main.Name = "main"
main.Size = UDim2.new(0, 660, 0, 520)
main.Position = UDim2.new(0.5, -330, 0.5, -260)
main.BackgroundColor3 = C.bg
main.BorderSizePixel = 0
main.Active = true
main.ClipsDescendants = true
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 12)
do
	local bgImg = Instance.new("ImageLabel")
	bgImg.Name = "ArcticBg"
	bgImg.Size = UDim2.fromScale(1, 1)
	bgImg.Position = UDim2.fromScale(0, 0)
	bgImg.BackgroundTransparency = 1
	bgImg.ImageTransparency = 0.4
	bgImg.ScaleType = Enum.ScaleType.Crop
	bgImg.ZIndex = 0
	bgImg.Parent = main
	Instance.new("UICorner", bgImg).CornerRadius = UDim.new(0, 12)
	local glowBgMap = { arctic="arctic_bg", tor="tor_bg", negro="negro_bg", rosa="rosa_bg" }

	local function getIconKey()
		return glowBgMap[store.theme] or "arctic_bg"
	end

	local function applyBg()
		local isGlow = THEMES[store.theme] and THEMES[store.theme]._glow
		bgImg.Visible = isGlow and true or false
		-- Con imagen se ven dos capas: entre las dos dejan pasar lo mismo.
		local v = _G.NXDS.VIDRIO.ventana
		main.BackgroundTransparency = isGlow and v / bgImg.ImageTransparency or v
		if isGlow then
			local iconKey = getIconKey()
			if _G.NXIcons and _G.NXIcons[iconKey] and _G.NXIcons[iconKey] ~= "" then
				bgImg.Image = _G.NXIcons[iconKey]
			end
		end
	end

	applyBg()
	local luz, filo = _G.NXDS.vidrio(main, 12)
	track(main:GetPropertyChangedSignal("Size"):Connect(function()   -- minimizada: sin relieve
		local si = main.Size.Y.Offset > 60
		luz.Visible, filo.Visible = si, si
	end))
	task.spawn(function()
		local iconKey = getIconKey()
		if not _G.NXEsperaIcono(iconKey, bgImg) then return end
		if bgImg and bgImg.Parent then
			bgImg.Image = _G.NXIcons[iconKey]
		end
	end)
	table.insert(repaintExtra, applyBg)
end
themed(main, "BackgroundColor3", "bg")
local stroke = Instance.new("UIStroke", main)
stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
do
	local function applyStroke()
		local isGlow = THEMES[store.theme] and THEMES[store.theme]._glow
		if isGlow then
			stroke.Color = C.accent
			stroke.Transparency = 0.15
			stroke.Thickness = 1.8
		else
			stroke.Color = C.border
			stroke.Transparency = 0.5
			stroke.Thickness = 1
		end
	end
	applyStroke()
	table.insert(repaintExtra, applyStroke)
end

local windowShadow = Instance.new("ImageLabel")
windowShadow.Name = "WindowShadow"
windowShadow.Active = false
windowShadow.BackgroundTransparency = 1
windowShadow.Image = "rbxassetid://6014261993"
windowShadow.ImageColor3 = Color3.fromRGB(0, 0, 0)
windowShadow.ImageTransparency = 0.6
windowShadow.ScaleType = Enum.ScaleType.Slice
windowShadow.SliceCenter = Rect.new(49, 49, 450, 450)
windowShadow.ZIndex = 0
windowShadow.Parent = gui
local function syncWindowShadow()
	windowShadow.Size = main.Size + UDim2.fromOffset(36, 36)   -- la luz viene de arriba a la izquierda
	windowShadow.Position = main.Position - UDim2.fromOffset(12, 10)
end
syncWindowShadow()
track(main:GetPropertyChangedSignal("Size"):Connect(syncWindowShadow))
track(main:GetPropertyChangedSignal("Position"):Connect(syncWindowShadow))
_G.NXEntrada.esconder(1, 16, windowShadow, main)          -- el tirador se suma al crearse

-- Header
local header = Instance.new("Frame", main)
header.Size = UDim2.new(1, 0, 0, 40)
header.BackgroundColor3 = C.bg
header.BackgroundTransparency = 1                         -- deja ver el cristal de la ventana
header.BorderSizePixel = 0
header.ClipsDescendants = true
themed(header, "BackgroundColor3", "bg")
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel", header)
title.Size = UDim2.new(1, -124, 1, 0)
title.Position = UDim2.new(0, 14, 0, 0)
title.BackgroundTransparency = 1
title.Font = Enum.Font.GothamBold
title.Text = "Roblox Profile Analyzer"
title.TextColor3 = C.text
title.TextSize = 15
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextTruncate = Enum.TextTruncate.AtEnd
themed(title, "TextColor3", "text")


do
	local function wlighten(c, k) return Color3.new(math.min(c.R+k,1), math.min(c.G+k,1), math.min(c.B+k,1)) end

	local ctrls = Instance.new("Frame", header)
	ctrls.Name = "WindowControls"
	ctrls.AnchorPoint = Vector2.new(1, 0.5)
	ctrls.Position = UDim2.new(1, -10, 0.5, 0)
	ctrls.AutomaticSize = Enum.AutomaticSize.X
	ctrls.Size = UDim2.fromOffset(0, 30)
	ctrls.BackgroundTransparency = 1
	ctrls.ZIndex = 4
	local lay = Instance.new("UIListLayout", ctrls)
	lay.FillDirection = Enum.FillDirection.Horizontal
	lay.HorizontalAlignment = Enum.HorizontalAlignment.Right
	lay.VerticalAlignment = Enum.VerticalAlignment.Center
	lay.Padding = UDim.new(0, 6)
	lay.SortOrder = Enum.SortOrder.LayoutOrder

	local shieldBtn = Instance.new("TextButton", ctrls)
	shieldBtn.LayoutOrder = 0
	shieldBtn.Size = UDim2.fromOffset(30, 30)
	shieldBtn.AutoButtonColor = false
	shieldBtn.Text = ""
	shieldBtn.BorderSizePixel = 0
	shieldBtn.BackgroundColor3 = C.neutral
	shieldBtn.ZIndex = 5
	Instance.new("UICorner", shieldBtn).CornerRadius = UDim.new(0, 6)
	themed(shieldBtn, "BackgroundColor3", "neutral")
	shieldBtn.BackgroundTransparency = 1          -- sin fondo: solo el icono
	local shieldSt = Instance.new("UIStroke", shieldBtn)
	shieldSt.Thickness = 1; shieldSt.Transparency = 1; shieldSt.Enabled = false
	themed(shieldSt, "Color", "border")
	local shieldIco = Instance.new("ImageLabel", shieldBtn)
	shieldIco.Size = UDim2.fromOffset(24, 24)
	shieldIco.ResampleMode = Enum.ResamplerMode.Default
	shieldIco.AnchorPoint = Vector2.new(0.5, 0.5)
	shieldIco.Position = UDim2.new(0.5, 0, 0.5, 0)
	shieldIco.BackgroundTransparency = 1
	shieldIco.ScaleType = Enum.ScaleType.Fit
	shieldIco.ZIndex = 6
	shieldIco.Image = ""
	shieldIco.ImageColor3 = C.good
	themed(shieldIco, "ImageColor3", "good")
	local shieldsOn = (Shield.flags.api and Shield.flags.data)
	local function refreshShieldBtn()
		shieldsOn = (Shield.flags.api and Shield.flags.data)
		-- Color según el estado REAL: verde ok/verificando, ámbar parcial
		-- (alguna protección apagada o faltan datos), rojo si algo falló.
		local st = Shield.estado()
		local color = (st == "error" and C.bad) or (st == "partial" and C.warn) or C.good
		if not shieldsOn and st == "loading" then color = C.warn end   -- falta una: aún no es verde
		if not (Shield.flags.api or Shield.flags.data) then color = C.bad end
		if shieldIco and shieldIco.Parent then
			shieldIco.ImageColor3 = color
		end
	end
	Shield.onChange(refreshShieldBtn)
	onRepaint(refreshShieldBtn)
	refreshShieldBtn()                            -- al arrancar: las protecciones pueden venir apagadas de otra sesión
	task.spawn(function()
		if not _G.NXEsperaIcono("shield", shieldIco) then return end
		if shieldIco and shieldIco.Parent then
			shieldIco.Image = _G.NXIcons.shield
		end
	end)
	track(shieldBtn.MouseEnter:Connect(function()
		motionTween(shieldBtn, TweenInfo.new(0.12), { BackgroundColor3 = wlighten(C.neutral, 0.12) })
	end))
	track(shieldBtn.MouseLeave:Connect(function()
		motionTween(shieldBtn, TweenInfo.new(0.16), { BackgroundColor3 = C.neutral })
	end))
	_G.NXDS.press(shieldBtn)
	track(shieldBtn.MouseButton1Click:Connect(function()
		local newState = not shieldsOn
		Shield.setFlag("api", newState, function() end)
		Shield.setFlag("data", newState, function() end)
		refreshShieldBtn()
		if _G.NXToast then
			_G.NXToast("shield", newState and "Shields activados" or "Shields desactivados")
		end
	end))

	local minBtn = Instance.new("TextButton", ctrls)
	minBtn.LayoutOrder = 1
	minBtn.Size = UDim2.fromOffset(30, 30)
	minBtn.AutoButtonColor = false
	minBtn.Text = ""
	minBtn.BorderSizePixel = 0
	minBtn.BackgroundTransparency = 1
	minBtn.ZIndex = 5
	Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)
	local bar = Instance.new("Frame", minBtn)
	bar.AnchorPoint = Vector2.new(0.5, 0.5)
	bar.Position = UDim2.new(0.5, 0, 0.5, 0)
	bar.Size = UDim2.fromOffset(13, 2)
	bar.BorderSizePixel = 0
	bar.ZIndex = 6
	Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
	themed(bar, "BackgroundColor3", "text")
	track(minBtn.MouseEnter:Connect(function()
		motionTween(minBtn, TweenInfo.new(0.12), { BackgroundColor3 = wlighten(C.neutral, 0.12) })
	end))
	track(minBtn.MouseLeave:Connect(function()
		motionTween(minBtn, TweenInfo.new(0.16), { BackgroundColor3 = C.neutral })
	end))
	_G.NXDS.press(minBtn)
	track(minBtn.MouseButton1Click:Connect(function() NXWin.toggleCollapse() end))

	local closeBtn = Instance.new("TextButton", ctrls)
	closeBtn.LayoutOrder = 2
	closeBtn.Size = UDim2.fromOffset(30, 30)
	closeBtn.AutoButtonColor = false
	closeBtn.Text = ""
	closeBtn.BorderSizePixel = 0
	closeBtn.BackgroundColor3 = C.bg
	closeBtn.ZIndex = 5
	Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)
	themed(closeBtn, "BackgroundColor3", "bg")
	closeBtn.BackgroundTransparency = 1
	local closeIco = Instance.new("ImageLabel", closeBtn)
	closeIco.Size = UDim2.fromOffset(24, 24)
	closeIco.AnchorPoint = Vector2.new(0.5, 0.5)
	closeIco.Position = UDim2.new(0.5, 0, 0.5, 0)
	closeIco.BackgroundTransparency = 1
	closeIco.Image = (_G.NXIcons and _G.NXIcons.close) or ""
	closeIco.ImageColor3 = C.text
	closeIco.ScaleType = Enum.ScaleType.Fit
	closeIco.ZIndex = 6
	themed(closeIco, "ImageColor3", "text")
	track(closeBtn.MouseEnter:Connect(function()
		motionTween(closeIco, TweenInfo.new(0.12), { ImageColor3 = C.bad })
	end))
	track(closeBtn.MouseLeave:Connect(function()
		motionTween(closeIco, TweenInfo.new(0.16), { ImageColor3 = C.text })
	end))
	_G.NXDS.press(closeBtn)
	track(closeBtn.MouseButton1Click:Connect(function() NXWin.animatedClose() end))
	task.spawn(function()
		if not _G.NXEsperaIcono("close", closeIco) then return end
		if closeIco and closeIco.Parent then
			closeIco.Image = _G.NXIcons.close
		end
	end)
end

-- ====================== CIRCULITOS DECORATIVOS (10px, más discretos) ======================
-- ====================== ANIMACIONES DE VENTANA (premium) ======================
do
	local introScale = Instance.new("UIScale", main)
	introScale.Scale = 1
	local maximized, prevSize, prevPos = false, nil, nil
	local windowCollapsed, savedCollapseSize, sizeTween = false, nil, nil

	-- Smoosh al arrastrar: UIScale propio, independiente de los tweens de tamaño
	-- de maximizar/colapsar (varios UIScale sobre el mismo objeto multiplican su
	-- escala sin pelearse). Local del `do` → no gasta registro de raíz.
	local dragSquish = Instance.new("UIScale", main)
	dragSquish.Name = "DragSquish"
	dragSquish.Scale = 1

	function NXWin.playOpenAnim()
		introScale.Scale = 1
		windowShadow.ImageTransparency = 0.6
	end

	-- Arrastre SIN efecto de escala: se eliminó el smoosh/apretón por completo
	-- (ni al agarrar ni al soltar) para que no haya rebote ni salto. La ventana
	-- solo se mueve de posición; dragSquish se mantiene fijo en 1.
	function NXWin.setDragSquish(on)
		dragSquish.Scale = 1
	end

	function NXWin.animatedClose()
		if _G.NXEntrada.cerrando then return end
		_G.NXEntrada.cerrando = true                      -- no entra nada más
		_G.NXEntrada.salirTodo(function() gui:Destroy() end)
		task.delay(1, function() if gui.Parent then gui:Destroy() end end)
	end

	function NXWin.toggleCollapse()
		-- A mitad de una animación main.Size es una altura intermedia: no se guarda.
		local enCurso = sizeTween and sizeTween.PlaybackState == Enum.PlaybackState.Playing
		if sizeTween then sizeTween:Cancel() end
		if not windowCollapsed and not (enCurso and savedCollapseSize) then savedCollapseSize = main.Size end
		windowCollapsed = not windowCollapsed
		local t = savedCollapseSize
		sizeTween = motionTween(main, TweenInfo.new(0.28, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Size = windowCollapsed and UDim2.new(t.X.Scale, t.X.Offset, 0, 40) or t })
	end

	function NXWin.toggleMaximize()
		local targetSize, targetPos
		if maximized then
			targetSize = prevSize or main.Size
			targetPos  = prevPos  or main.Position
			maximized = false
		else
			prevSize = (windowCollapsed and savedCollapseSize) or main.Size
			prevPos  = main.Position
			local cam = workspace.CurrentCamera
			local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)
			local w = math.max(MIN_W, math.floor(vp.X * 0.9))
			local h = math.max(MIN_H, math.floor(vp.Y * 0.9))
			targetSize = UDim2.new(0, w, 0, h)
			targetPos  = UDim2.fromOffset(math.floor(vp.X * 0.05), math.floor(vp.Y * 0.05))
			maximized = true
		end
		windowCollapsed = false
		motionTween(main, TweenInfo.new(0.34, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Size = targetSize, Position = targetPos })
	end
end

NXWin.playOpenAnim()


-- ====================== BÚSQUEDA EXPANDABLE ======================
local searchFrame = Instance.new("Frame", main)
searchFrame.Size = UDim2.new(1, -24, 0, 38)
searchFrame.Position = UDim2.new(0, 12, 0, 46)
searchFrame.BackgroundTransparency = 1
searchFrame.ClipsDescendants = true

local searchBox
local searchIcon
do
	local SEARCH_COLLAPSED_W = 36
	local SEARCH_EXPANDED_W_SCALE = 1
	local SEARCH_EXPANDED_W_OFFSET = -126

	local searchContainer = Instance.new("Frame", searchFrame)
	searchContainer.Name = "SearchContainer"
	searchContainer.Size = UDim2.fromOffset(SEARCH_COLLAPSED_W, 34)
	searchContainer.Position = UDim2.new(0, 2, 0, 2)
	searchContainer.BackgroundColor3 = C.input
	searchContainer.BorderSizePixel = 0
	searchContainer.ClipsDescendants = true
	Instance.new("UICorner", searchContainer).CornerRadius = UDim.new(0, 10)
	themed(searchContainer, "BackgroundColor3", "input")

	local scStroke = Instance.new("UIStroke", searchContainer)
	scStroke.Thickness = 1
	scStroke.Transparency = 0.7
	scStroke.Color = C.border
	scStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	themed(scStroke, "Color", "border")

	local lupaBtn = Instance.new("ImageButton", searchContainer)
	lupaBtn.Name = "LupaBtn"
	lupaBtn.Size = UDim2.fromOffset(18, 18)
	lupaBtn.Position = UDim2.new(0, 10, 0.5, -9)
	lupaBtn.BackgroundTransparency = 1
	lupaBtn.ImageColor3 = C.subtext
	lupaBtn.AutoButtonColor = false
	lupaBtn.Image = (_G.NXSearchIcon ~= "") and _G.NXSearchIcon or "rbxassetid://6031154871"
	lupaBtn.ScaleType = Enum.ScaleType.Fit
	themed(lupaBtn, "ImageColor3", "subtext")
	task.spawn(function()
		local tries = 0
		while not (_G.NXSearchIcon and _G.NXSearchIcon ~= "") do
			tries = tries + 1
			if tries > 50 then return end
			task.wait(0.2)
		end
		if lupaBtn and lupaBtn.Parent then lupaBtn.Image = _G.NXSearchIcon end
	end)

	searchIcon = lupaBtn

	searchBox = Instance.new("TextBox", searchContainer)
	searchBox.Name = "SearchBox"
	searchBox.Size = UDim2.new(1, -76, 1, 0)
	searchBox.Position = UDim2.new(0, 38, 0, 0)
	searchBox.PlaceholderText = "Buscar en el servidor o en todo Roblox"
	searchBox.PlaceholderColor3 = C.textDisabled
	searchBox.Text = ""
	searchBox.Font = Enum.Font.Gotham
	searchBox.TextSize = 13
	searchBox.BackgroundTransparency = 1
	searchBox.TextColor3 = C.text
	searchBox.ClearTextOnFocus = false
	searchBox.BorderSizePixel = 0
	searchBox.TextXAlignment = Enum.TextXAlignment.Left
	searchBox.TextTransparency = 1
	searchBox.ClipsDescendants = true
	searchBox.Active = false
	searchBox.Interactable = false
	themed(searchBox, "TextColor3", "text")
	themed(searchBox, "PlaceholderColor3", "textDisabled")
	local sbPad = Instance.new("UIPadding", searchBox)
	sbPad.PaddingRight = UDim.new(0, 8)

	local closeBtn = Instance.new("ImageButton", searchContainer)
	closeBtn.Name = "SearchCloseBtn"
	closeBtn.Size = UDim2.fromOffset(24, 24)
	closeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	closeBtn.Position = UDim2.new(1, -22, 0.5, 0)
	closeBtn.BackgroundTransparency = 1
	closeBtn.AutoButtonColor = false
	closeBtn.ImageTransparency = 1
	closeBtn.Visible = false
	closeBtn.ZIndex = searchContainer.ZIndex + 2
	closeBtn.ScaleType = Enum.ScaleType.Fit
	if _G.NXIcons and _G.NXIcons.close and _G.NXIcons.close ~= "" then
		closeBtn.Image = _G.NXIcons.close
	else
		closeBtn.Image = "rbxassetid://6031094678"
	end
	closeBtn.ImageColor3 = C.subtext
	themed(closeBtn, "ImageColor3", "subtext")

	track(closeBtn.MouseEnter:Connect(function()
		if not ANIM.enabled then return end
		TweenService:Create(closeBtn, TweenInfo.new(0.15, Enum.EasingStyle.Quint), {
			ImageColor3 = C.text
		}):Play()
	end))
	track(closeBtn.MouseLeave:Connect(function()
		if not ANIM.enabled then return end
		TweenService:Create(closeBtn, TweenInfo.new(0.2, Enum.EasingStyle.Quint), {
			ImageColor3 = C.subtext
		}):Play()
	end))

	local expanded = false
	local expandTw, collapseTw, textTw

	local function expandSearch()
		if expanded then return end
		expanded = true
		if collapseTw then pcall(function() collapseTw:Cancel() end) end
		local info = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		expandTw = TweenService:Create(searchContainer, info, {
			Size = UDim2.new(SEARCH_EXPANDED_W_SCALE, SEARCH_EXPANDED_W_OFFSET, 0, 34)
		})
		expandTw:Play()
		searchBox.Active = true
		searchBox.Interactable = true
		textTw = TweenService:Create(searchBox, info, { TextTransparency = 0 })
		textTw:Play()
		TweenService:Create(scStroke, info, { Transparency = 0.1, Color = C.accent, Thickness = 1.5 }):Play()
		TweenService:Create(lupaBtn, info, { ImageColor3 = C.accent }):Play()
		closeBtn.Visible = true
		TweenService:Create(closeBtn, info, { ImageTransparency = 0 }):Play()
		task.delay(0.32, function()
			if expanded and searchBox and searchBox.Parent then
				searchBox:CaptureFocus()
			end
		end)
	end

	local function collapseSearch(force)
		if not expanded then return end
		if not force and searchBox.Text ~= "" then return end
		if force then searchBox.Text = "" end
		expanded = false
		searchBox.Active = false
		searchBox.Interactable = false
		if expandTw then pcall(function() expandTw:Cancel() end) end
		local info = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		collapseTw = TweenService:Create(searchContainer, info, {
			Size = UDim2.fromOffset(SEARCH_COLLAPSED_W, 34)
		})
		collapseTw:Play()
		textTw = TweenService:Create(searchBox, info, { TextTransparency = 1 })
		textTw:Play()
		TweenService:Create(scStroke, info, { Transparency = 0.7, Color = C.border, Thickness = 1 }):Play()
		TweenService:Create(lupaBtn, info, { ImageColor3 = C.subtext }):Play()
		TweenService:Create(closeBtn, info, { ImageTransparency = 1 }):Play()
		task.delay(0.25, function()
			if not expanded then closeBtn.Visible = false end
		end)
	end

	track(closeBtn.MouseButton1Click:Connect(function()
		searchBox:ReleaseFocus()
		collapseSearch(true)
	end))

	track(lupaBtn.MouseButton1Click:Connect(function()
		if not expanded then
			expandSearch()
		else
			searchBox:CaptureFocus()
		end
	end))

	track(searchContainer.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			if not expanded then
				expandSearch()
			end
		end
	end))

	track(searchBox.FocusLost:Connect(function(enterPressed)
		if not enterPressed then
			task.delay(0.2, function()
				if searchBox.Text == "" then
					collapseSearch()
				end
			end)
		end
	end))

	track(UserInputService.InputBegan:Connect(function(input, gpe)
		if gpe then return end
		if input.KeyCode == Enum.KeyCode.Escape and expanded then
			searchBox:ReleaseFocus()
			collapseSearch(true)
		end
	end))

	track(searchContainer.MouseEnter:Connect(function()
		if expanded or not ANIM.enabled then return end
		local isGlow = THEMES[store.theme] and THEMES[store.theme]._glow
		TweenService:Create(scStroke, TweenInfo.new(0.2, Enum.EasingStyle.Quint), {
			Transparency = isGlow and 0.15 or 0.4, Color = C.accent
		}):Play()
		TweenService:Create(lupaBtn, TweenInfo.new(0.2, Enum.EasingStyle.Quint), {
			ImageColor3 = C.accent
		}):Play()
	end))
	track(searchContainer.MouseLeave:Connect(function()
		if expanded or not ANIM.enabled then return end
		local isGlow = THEMES[store.theme] and THEMES[store.theme]._glow
		TweenService:Create(scStroke, TweenInfo.new(0.25, Enum.EasingStyle.Quint), {
			Transparency = isGlow and 0.35 or 0.7, Color = isGlow and C.accent or C.border
		}):Play()
		if not isGlow then
			TweenService:Create(lupaBtn, TweenInfo.new(0.25, Enum.EasingStyle.Quint), {
				ImageColor3 = C.subtext
			}):Play()
		end
	end))

	local searchGrad = Instance.new("UIGradient", searchContainer)
	searchGrad.Rotation = 90

	local function applySearchGlass()
		local isGlow = THEMES[store.theme] and THEMES[store.theme]._glow
		searchContainer.BackgroundTransparency = isGlow and 0.40 or 0
		if isGlow then
			searchGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(1, C.input),
			})
			searchGrad.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.90),
				NumberSequenceKeypoint.new(0.5, 0.95),
				NumberSequenceKeypoint.new(1, 1),
			})
			if expanded then
				scStroke.Transparency = 0.1
				scStroke.Color = C.accent
				scStroke.Thickness = 1.5
			else
				scStroke.Color = C.accent
				scStroke.Transparency = 0.35
				scStroke.Thickness = 1.5
				lupaBtn.ImageColor3 = C.accent
			end
		else
			searchGrad.Transparency = NumberSequence.new(1)
			if not expanded then
				scStroke.Transparency = 0.7
				scStroke.Color = C.border
				scStroke.Thickness = 1
				lupaBtn.ImageColor3 = C.subtext
			end
		end
	end
	applySearchGlass()
	table.insert(repaintExtra, applySearchGlass)
end

local analyze
local function hideAllSuggestions() end
local function showSuggestions(_) end
local function ensureSuggestionItem(_) return nil end

local analyzeBtn = Instance.new("TextButton", searchFrame)
analyzeBtn.Size = UDim2.new(0, 110, 0, 34)
analyzeBtn.AnchorPoint = Vector2.new(1, 0)
analyzeBtn.Position = UDim2.new(1, 0, 0, 2)
analyzeBtn.BackgroundColor3 = C.accent
analyzeBtn.Text = "Analizar"
analyzeBtn.Font = Enum.Font.GothamBold
analyzeBtn.TextSize = 13
analyzeBtn.TextColor3 = C.onAccent
analyzeBtn.BorderSizePixel = 0
Instance.new("UICorner", analyzeBtn).CornerRadius = UDim.new(0, 8)
themed(analyzeBtn, "BackgroundColor3", "accent")
themed(analyzeBtn, "TextColor3", "onAccent")
addHoverStroke(analyzeBtn)

-- Status label DEBAJO del search bar (full width, no se corta)
local statusLabel = Instance.new("TextLabel", searchFrame); _G.NXStatusLabel = statusLabel
statusLabel.Size = UDim2.new(1, 0, 0, 16)
statusLabel.Position = UDim2.new(0, 0, 0, 35)
statusLabel.BackgroundTransparency = 1
statusLabel.Font = Enum.Font.Gotham
statusLabel.TextSize = 11
statusLabel.TextColor3 = C.subtext
statusLabel.Text = ""
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextTruncate = Enum.TextTruncate.AtEnd
themed(statusLabel, "TextColor3", "subtext")
statusLabel.Visible = false
statusLabel.Size = UDim2.new(0, 0, 0, 0)

-- ====================== PESTAÑAS ======================
local tabBar = Instance.new("ScrollingFrame", main)
tabBar.Size = UDim2.new(1, -24, 0, 34)
tabBar.Position = UDim2.new(0, 12, 0, 88)
tabBar.BackgroundColor3 = C.bg
tabBar.BackgroundTransparency = 1
themed(tabBar, "BackgroundColor3", "bg")
tabBar.BorderSizePixel = 0
tabBar.ZIndex = 3
tabBar.ScrollBarThickness = 2
tabBar.ScrollBarImageColor3 = C.accent
themed(tabBar, "ScrollBarImageColor3", "accent")
tabBar.ScrollingDirection = Enum.ScrollingDirection.X
tabBar.CanvasSize = UDim2.new(0, 0, 0, 0)
tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
tabBar.Selectable = false
local tabLayout = Instance.new("UIListLayout", tabBar)
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 6)
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center

local content = Instance.new("Frame", main)
content.Size = UDim2.new(1, -24, 1, -124)
content.Position = UDim2.new(0, 12, 0, 120)
content.BackgroundTransparency = 1

local transitionOverlay = Instance.new("Frame", content)
transitionOverlay.Name = "TransitionOverlay"
transitionOverlay.Size = UDim2.new(1, 0, 1, 0)
transitionOverlay.BackgroundColor3 = C.bg
transitionOverlay.BorderSizePixel = 0
transitionOverlay.ZIndex = 50
transitionOverlay.Visible = false
themed(transitionOverlay, "BackgroundColor3", "bg")

local tabs, pages = {}, {}
local tabByPage = {}
local onShowByPage = {}
local activeTab = nil

-- Indicador compartido: no participa en el layout ni cambia la geometría de
-- las tabs. Es el mismo fondo activo de siempre, pero ahora viaja entre ellas
-- y adopta exactamente el ancho de la tab seleccionada.
local tabIndicator = Instance.new("Frame", main)
tabIndicator.Name = "TabActiveIndicator"
tabIndicator.Size = UDim2.fromOffset(0, 0)
tabIndicator.Position = UDim2.fromOffset(0, 0)
tabIndicator.BackgroundColor3 = C.accent
tabIndicator.BackgroundTransparency = 0.15
tabIndicator.BorderSizePixel = 0
tabIndicator.Active = false
tabIndicator.ZIndex = 2
Instance.new("UICorner", tabIndicator).CornerRadius = _G.NXDS.corner.sm
themed(tabIndicator, "BackgroundColor3", "accent")

local function syncTabIndicator(animate)
	if NXWin.enNovedades then tabIndicator.Visible = false; return end
	if not activeTab or not activeTab.Parent then return end
	local mainSize = main.AbsoluteSize
	local mainPos = main.AbsolutePosition
	local tabPos = activeTab.AbsolutePosition
	local tabSize = activeTab.AbsoluteSize
	if mainSize.X <= 0 or mainSize.Y <= 0 or tabSize.X <= 0 then return end
	local barPos = tabBar.AbsolutePosition
	local barSize = tabBar.AbsoluteSize
	-- Como el indicador vive fuera del ScrollingFrame para no alterar su
	-- UIListLayout, se oculta si la tab activa queda fuera del área visible.
	if tabPos.X < barPos.X or (tabPos.X + tabSize.X) > (barPos.X + barSize.X) then
		tabIndicator.Visible = false
		return
	end
	tabIndicator.Visible = true

	-- AbsolutePosition incluye el UIScale de la ventana. Convertimos de vuelta
	-- al espacio local de `main` para que el indicador siga alineado al arrastrar,
	-- maximizar, redimensionar o animar el panel.
	local logicalW = main.Size.X.Offset
	local logicalH = main.Size.Y.Offset
	if logicalW <= 0 or logicalH <= 0 then return end
	local scaleX = mainSize.X / logicalW
	local scaleY = mainSize.Y / logicalH
	if scaleX <= 0 or scaleY <= 0 then return end
	local targetPos = UDim2.fromOffset(
		math.round((tabPos.X - mainPos.X) / scaleX),
		math.round((tabPos.Y - mainPos.Y) / scaleY)
	)
	local targetSize = UDim2.fromOffset(
		math.round(tabSize.X / scaleX),
		math.round(tabSize.Y / scaleY)
	)
	if animate and ANIM.enabled then
		motionTween(tabIndicator,
			_G.NXDS.motion.slow,
			{ Position = targetPos, Size = targetSize })
	else
		tabIndicator.Position = targetPos
		tabIndicator.Size = targetSize
	end
end

local function paintTabs(animate)
	for _, t in ipairs(tabs) do
		local isActive = (t == activeTab)
		local targetColor = isActive and C.onAccent or C.subtext
		-- El indicador conserva la misma apariencia que antes tenía el botón
		-- activo; el fondo del botón se deja transparente para que se vea viajar.
		local targetBg = isActive and C.accent or C.bg
		if animate and ANIM.enabled then
			motionTween(t, _G.NXDS.motion.base, {
				BackgroundColor3 = targetBg,
				BackgroundTransparency = 1,
				TextColor3 = targetColor,
				TextTransparency = 0,
			})
		else
			t.BackgroundColor3 = targetBg
			t.BackgroundTransparency = 1
			t.TextColor3 = targetColor
			t.TextTransparency = 0
		end
	end
	tabIndicator.BackgroundColor3 = C.accent
	syncTabIndicator(animate)
end
onRepaint(paintTabs)

-- El indicador se mantiene sincronizado aun si el layout cambia, el usuario
-- desplaza la barra horizontal o la ventana se redimensiona.
track(tabBar:GetPropertyChangedSignal("CanvasPosition"):Connect(function() syncTabIndicator(false) end))
track(tabLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
	task.defer(function() syncTabIndicator(false) end)
end))
track(main:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() syncTabIndicator(false) end))

-- Tabs a todo el ancho: cada tab = ancho natural (texto + 24 px) + reparto igual
-- del espacio sobrante, así "Ajustes" termina en el borde derecho y se mantiene
-- la jerarquía (las tabs con texto largo siguen siendo más anchas). Si no caben,
-- vuelve al modo natural con scroll horizontal. Se recalcula al redimensionar.
-- En NXWin (no local de raíz).
do
	local TS_ = game:GetService("TextService")
	local GAP = 6
	local fitting = false
	function NXWin.fitTabs()
		if fitting then return end
		fitting = true
		local vis = {}
		for _, t in ipairs(tabs) do if t.Visible then vis[#vis + 1] = t end end
		local avail = main.Size.X.Offset - 24
		if avail <= 0 then avail = tabBar.AbsoluteSize.X end
		local n = #vis
		if n > 0 and avail > 0 then
			local nat, sum = {}, 0
			for i, t in ipairs(vis) do
				local w = TS_:GetTextSize(t.Text, t.TextSize, t.Font, Vector2.new(1e4, 100)).X + 24
				nat[i] = math.ceil(w); sum = sum + nat[i]
			end
			local extra = avail - sum - GAP * (n - 1)
			if extra >= 0 then
				local add = math.floor(extra / n)
				local rem = extra - add * n
				for i, t in ipairs(vis) do
					t.AutomaticSize = Enum.AutomaticSize.None
					-- El último absorbe el redondeo para cerrar exacto en el borde.
					t.Size = UDim2.new(0, nat[i] + add + (i == n and rem or 0), 0, 28)
				end
				tabBar.CanvasPosition = Vector2.new(0, 0)
			else
				for _, t in ipairs(vis) do
					t.Size = UDim2.new(0, 0, 0, 28)
					t.AutomaticSize = Enum.AutomaticSize.X
				end
			end
		end
		fitting = false
		task.defer(function() syncTabIndicator(false) end)
	end
end
track(main:GetPropertyChangedSignal("Size"):Connect(function() NXWin.fitTabs() end))

local function showPage(page)
	if NXWin.cerrarNovedades then NXWin.cerrarNovedades(true) end
	for _, p in pairs(pages) do
		if p ~= page then
			p.Visible = false
		end
	end

	page.Visible = true
	page.Position = UDim2.new(0, 0, 0, 0)

	if ANIM.enabled then
		page.Position = UDim2.new(0, 0, 0, 8)
		motionTween(page, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Position = UDim2.new(0, 0, 0, 0) })
	end

	-- Entradas de tarjetas pendientes: se ven al abrir la pestaña, no ocultas.
	local cola = NXWin.entradas and NXWin.entradas[page]
	if cola then
		NXWin.entradas[page] = nil
		for _, fn in ipairs(cola) do pcall(fn) end
	end

	activeTab = tabByPage[page]
	paintTabs(true)
	local cb = onShowByPage[page]
	if cb then pcall(cb) end
end

local function createTab(name, page, onShow)
	local btn = Instance.new("TextButton", tabBar)
	-- Sin recuadro al hacer click: ni AutoButtonColor ni el marco de selección nativo.
	btn.AutoButtonColor = false
	btn.Selectable = false
	do  -- marco de selección nativo invisible (por si el cliente lo dibuja igual)
		local noSel = Instance.new("Frame")
		noSel.BackgroundTransparency = 1; noSel.BorderSizePixel = 0
		noSel.Size = UDim2.fromScale(0, 0)
		btn.SelectionImageObject = noSel
	end
	-- Si algo vuelve a activar AutoButtonColor, se apaga al instante.
	track(btn:GetPropertyChangedSignal("AutoButtonColor"):Connect(function()
		if btn.AutoButtonColor then btn.AutoButtonColor = false end
	end))
	btn.Size = UDim2.new(0, 0, 0, 28)
	btn.AutomaticSize = Enum.AutomaticSize.X
	btn.LayoutOrder = #tabs
	btn.BackgroundColor3 = C.bg
	btn.BackgroundTransparency = 1
	btn.Text = name
	btn.Font = Enum.Font.GothamMedium
	btn.TextSize = 11
	btn.TextColor3 = C.subtext
	btn.BorderSizePixel = 0
	btn.ZIndex = 3
	Instance.new("UICorner", btn).CornerRadius = _G.NXDS.corner.sm
	local tp = Instance.new("UIPadding", btn)
	tp.PaddingLeft = UDim.new(0, 12); tp.PaddingRight = UDim.new(0, 12)
	-- Sin press-scale en tabs: el indicador mide AbsoluteSize de la tab y quedaría desalineado.
	track(btn.MouseEnter:Connect(function()
		if btn ~= activeTab then
			motionTween(btn, _G.NXDS.motion.base, { TextColor3 = C.text })
		end
	end))
	track(btn.MouseLeave:Connect(function()
		if btn ~= activeTab then
			motionTween(btn, _G.NXDS.motion.slow, { TextColor3 = C.subtext })
		end
	end))
	tabByPage[page] = btn
	if onShow then onShowByPage[page] = onShow end
	track(btn.MouseButton1Click:Connect(function()
		if NXWin.analyzing then return end
		showPage(page)
	end))
	table.insert(tabs, btn)
	table.insert(pages, page)
	if #tabs == 1 then
		activeTab = btn
		page.Visible = true
	end
	paintTabs(false)
	track(btn:GetPropertyChangedSignal("Visible"):Connect(function() NXWin.fitTabs() end))
	NXWin.fitTabs()
	task.defer(function() syncTabIndicator(false) end)
	return btn
end

local function makeScroll(parent)
	local sf = Instance.new("ScrollingFrame", parent)
	sf.Size = UDim2.new(1, 0, 1, 0)
	sf.BackgroundTransparency = 1
	sf.BorderSizePixel = 0
	sf.ScrollBarThickness = 0
	sf.ScrollBarImageColor3 = C.accent
	sf.CanvasSize = UDim2.new(0, 0, 0, 0)
	sf.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sf.ClipsDescendants = true
	sf.ScrollingDirection = Enum.ScrollingDirection.Y
	sf.ElasticBehavior = Enum.ElasticBehavior.Always
	themed(sf, "ScrollBarImageColor3", "accent")
	local layout = Instance.new("UIListLayout", sf)
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	local pad = Instance.new("UIPadding", sf)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 8)

	do
		local sTarget = 0
		local sCurrent = 0
		local sMoving = false
		local SMOOTH = 0.0004
		local STEP = 50

		local sConn
		local function startSmooth()
			if sConn then return end
			sConn = track(game:GetService("RunService").RenderStepped:Connect(function(dt)
				if not sf or not sf.Parent then sConn:Disconnect(); sConn = nil return end
				local maxY = math.max(0, sf.AbsoluteCanvasSize.Y - sf.AbsoluteSize.Y)
				sTarget = math.clamp(sTarget, 0, maxY)
				local alpha = 1 - SMOOTH ^ math.min(dt, 0.05)
				sCurrent = sCurrent + (sTarget - sCurrent) * alpha
				if math.abs(sTarget - sCurrent) < 0.5 then
					sCurrent = sTarget
					sf.CanvasPosition = Vector2.new(0, sCurrent)
					sConn:Disconnect(); sConn = nil
					return
				end
				sf.CanvasPosition = Vector2.new(0, sCurrent)
			end))
		end
		track({ Disconnect = function() if sConn then sConn:Disconnect(); sConn = nil end end })

		track(sf.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				if not sConn then sCurrent = sf.CanvasPosition.Y; sTarget = sCurrent end
				local maxY = math.max(0, sf.AbsoluteCanvasSize.Y - sf.AbsoluteSize.Y)
				sTarget = math.clamp(sTarget - input.Position.Z * STEP, 0, maxY)
				startSmooth()
			end
		end))

		sf.ScrollingEnabled = false
	end

	return sf
end

local profilePage = Instance.new("Frame", content)
profilePage.Size = UDim2.new(1, 0, 1, 0)
profilePage.BackgroundTransparency = 1
profilePage.Visible = false
local profileScroll = makeScroll(profilePage)

local statsPage = Instance.new("Frame", content)
statsPage.Size = UDim2.new(1, 0, 1, 0)
statsPage.BackgroundTransparency = 1
statsPage.Visible = false
local statsScroll = makeScroll(statsPage)

local itemsPage = Instance.new("Frame", content)
itemsPage.Size = UDim2.new(1, 0, 1, 0)
itemsPage.BackgroundTransparency = 1
itemsPage.Visible = false
local itemsScroll = makeScroll(itemsPage)

local analysisPage = Instance.new("Frame", content)
analysisPage.Size = UDim2.new(1, 0, 1, 0)
analysisPage.BackgroundTransparency = 1
analysisPage.Visible = false
local analysisScroll = makeScroll(analysisPage)

local settingsPage = Instance.new("Frame", content)
settingsPage.Size = UDim2.new(1, 0, 1, 0)
settingsPage.BackgroundTransparency = 1
settingsPage.Visible = false
local settingsScroll = makeScroll(settingsPage)

-- ====================== ABRIR URL ======================
local GuiService = game:GetService("GuiService")

-- No elevamos la identidad del hilo para abrir enlaces. Esa elevación depende
-- del executor, amplía privilegios sin necesidad y puede afectar sistemas del
-- cliente. Si la API protegida no está disponible, caemos a los fallbacks.
local function openURL(url)
	-- [SEGURIDAD] shellexecute ejecutaría cualquier ruta/comando: solo https:// limpio.
	if type(url) ~= "string" or not url:match("^https://[%w%.%-]+%.%a+[/%w%-%._~:%?#@!%$&'%(%)%*%+,;=%%]*$") then
		return false
	end
	-- 1) NAVEGADOR NATIVO de Roblox. Puede no estar disponible con identidad
	-- normal; ese fallo es esperado y se maneja con los fallbacks de abajo.
	local ok = pcall(function() GuiService:OpenBrowserWindow(url) end)
	if ok then return true end
	local candidates = {
		rawget(_G, "open_url"), rawget(_G, "openurl"), rawget(_G, "openUrl"), rawget(_G, "OpenURL"),
		rawget(_G, "shellexecute"), rawget(_G, "shell_execute"), rawget(_G, "shellExecute"), rawget(_G, "ShellExecute"),
		rawget(_G, "openbrowser"), rawget(_G, "browse"),
		syn and syn.open_url, syn and syn.openurl,
		krnl and krnl.open_url,
		fluxus and fluxus.open_url, fluxus and fluxus.openurl,
		hydrogen and hydrogen.open_url,
		velocity and velocity.open_url,
		wave and wave.open_url,
		xeno and xeno.open_url, xeno and xeno.openurl,
	}
	for _, fn in ipairs(candidates) do
		if type(fn) == "function" then
			local okExec = pcall(fn, url)
			if okExec then return true end
		end
	end

	-- [SEGURIDAD] Eliminado el fallback por puerto de depuración (9222): exigía
	-- abrir el navegador con --remote-debugging-port, que deja controlarlo a cualquier programa.
	clipboard(url)
	return false
end

-- ====================== MODAL DE LINK ======================
local function showLinkModal(url)
	local existing = gui:FindFirstChild("LinkModal")
	if existing then existing:Destroy() end
	local DS = _G.NXDS

	local overlay = Instance.new("Frame", gui)
	overlay.Name = "LinkModal"
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 50
	overlay.Active = true                                 -- no deja pasar clics

	local box = Instance.new("Frame", overlay)
	box.Size = UDim2.new(0, 440, 0, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.new(0.5, 0, 0.5, 0)
	box.BackgroundColor3 = C.elevated
	box.BorderSizePixel = 0
	box.ClipsDescendants = false
	box.ZIndex = 51
	themed(box, "BackgroundColor3", "elevated")
	Instance.new("UICorner", box).CornerRadius = DS.corner.lg
	local boxStroke = Instance.new("UIStroke", box)
	boxStroke.Color = C.border; boxStroke.Thickness = 1; boxStroke.Transparency = 0.1
	themed(boxStroke, "Color", "border")

	local bPad = Instance.new("UIPadding", box)
	bPad.PaddingTop = UDim.new(0, 20); bPad.PaddingBottom = UDim.new(0, 20)
	bPad.PaddingLeft = UDim.new(0, 20); bPad.PaddingRight = UDim.new(0, 20)
	local bLay = Instance.new("UIListLayout", box)
	bLay.Padding = UDim.new(0, 12); bLay.SortOrder = Enum.SortOrder.LayoutOrder
	bLay.HorizontalAlignment = Enum.HorizontalAlignment.Center

	local headRow = Instance.new("Frame", box)
	headRow.LayoutOrder = 0
	headRow.Size = UDim2.new(1, 0, 0, 30)
	headRow.BackgroundTransparency = 1
	headRow.ZIndex = 52

	local checkIcon = Instance.new("Frame", headRow)
	checkIcon.Size = UDim2.new(0, 30, 0, 30)
	checkIcon.BackgroundColor3 = C.good
	checkIcon.BackgroundTransparency = 0.82
	checkIcon.BorderSizePixel = 0
	checkIcon.ZIndex = 52
	Instance.new("UICorner", checkIcon).CornerRadius = DS.corner.sm
	local checkLbl = Instance.new("TextLabel", checkIcon)
	checkLbl.Size = UDim2.new(1, 0, 1, 0)
	checkLbl.BackgroundTransparency = 1
	checkLbl.Text = "✓"
	checkLbl.Font = Enum.Font.GothamBold
	checkLbl.TextSize = DS.text.lg
	checkLbl.TextColor3 = C.good
	checkLbl.ZIndex = 52

	local mtitle = Instance.new("TextLabel", headRow)
	mtitle.Size = UDim2.new(1, -80, 1, 0)                 -- deja libre el botón de cerrar
	mtitle.Position = UDim2.new(0, 40, 0, 0)
	mtitle.BackgroundTransparency = 1
	mtitle.Font = Enum.Font.GothamBold
	mtitle.TextSize = DS.text.lg
	mtitle.TextColor3 = C.good
	mtitle.Text = "Link copiado al portapapeles"
	mtitle.TextXAlignment = Enum.TextXAlignment.Left
	mtitle.TextTruncate = Enum.TextTruncate.AtEnd
	mtitle.ZIndex = 52

	local info = Instance.new("TextLabel", box)
	info.LayoutOrder = 1
	info.Size = UDim2.new(1, 0, 0, 0)
	info.AutomaticSize = Enum.AutomaticSize.Y
	info.BackgroundTransparency = 1
	info.Font = Enum.Font.Gotham
	info.TextSize = DS.text.md
	info.TextColor3 = C.subtext
	info.Text = "No se puede abrir el navegador desde aquí, "
		.. "pero el link ya está copiado en tu portapapeles."
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.TextYAlignment = Enum.TextYAlignment.Top
	info.TextWrapped = true
	info.ZIndex = 52
	themed(info, "TextColor3", "subtext")

	local stepsCard = Instance.new("Frame", box)
	stepsCard.LayoutOrder = 2
	stepsCard.Size = UDim2.new(1, 0, 0, 0)
	stepsCard.AutomaticSize = Enum.AutomaticSize.Y
	stepsCard.BackgroundColor3 = C.surface
	stepsCard.BorderSizePixel = 0
	stepsCard.ZIndex = 52
	themed(stepsCard, "BackgroundColor3", "surface")
	Instance.new("UICorner", stepsCard).CornerRadius = DS.corner.md
	local stepsPad = Instance.new("UIPadding", stepsCard)
	stepsPad.PaddingTop = UDim.new(0, 10); stepsPad.PaddingBottom = UDim.new(0, 10)
	stepsPad.PaddingLeft = UDim.new(0, 12); stepsPad.PaddingRight = UDim.new(0, 12)
	local stepsLbl = Instance.new("TextLabel", stepsCard)
	stepsLbl.Size = UDim2.new(1, 0, 0, 0)
	stepsLbl.AutomaticSize = Enum.AutomaticSize.Y
	stepsLbl.BackgroundTransparency = 1
	stepsLbl.Font = Enum.Font.Gotham
	stepsLbl.TextSize = DS.text.md
	stepsLbl.LineHeight = 1.25
	stepsLbl.TextColor3 = C.text
	stepsLbl.Text = "1. Alt+Tab a tu navegador\n"
		.. "2. Click en la barra de direcciones\n"
		.. "3. Pega con Ctrl+V y dale Enter"
	stepsLbl.TextXAlignment = Enum.TextXAlignment.Left
	stepsLbl.TextWrapped = true
	stepsLbl.ZIndex = 52
	themed(stepsLbl, "TextColor3", "text")

	local urlBox = Instance.new("TextBox", box)
	urlBox.LayoutOrder = 3
	urlBox.Size = UDim2.new(1, 0, 0, 0)
	urlBox.AutomaticSize = Enum.AutomaticSize.Y           -- el link se ve entero, en las líneas que haga falta
	urlBox.TextWrapped = true
	urlBox.BackgroundColor3 = C.surface
	urlBox.TextColor3 = C.accent
	urlBox.Font = Enum.Font.Code
	urlBox.TextSize = DS.text.sm
	urlBox.Text = url
	urlBox.TextEditable = false
	urlBox.ClearTextOnFocus = false
	urlBox.TextXAlignment = Enum.TextXAlignment.Left
	urlBox.BorderSizePixel = 0
	urlBox.ZIndex = 52
	themed(urlBox, "BackgroundColor3", "surface")
	themed(urlBox, "TextColor3", "accent")
	Instance.new("UICorner", urlBox).CornerRadius = DS.corner.sm
	local urlPadding = Instance.new("UIPadding", urlBox)
	urlPadding.PaddingLeft = UDim.new(0, 12); urlPadding.PaddingRight = UDim.new(0, 12)
	urlPadding.PaddingTop = UDim.new(0, 9); urlPadding.PaddingBottom = UDim.new(0, 9)

	local btnRow = Instance.new("Frame", box)
	btnRow.LayoutOrder = 4
	btnRow.Size = UDim2.new(1, 0, 0, 36)
	btnRow.BackgroundTransparency = 1
	btnRow.ZIndex = 52
	local btnLay = Instance.new("UIListLayout", btnRow)
	btnLay.FillDirection = Enum.FillDirection.Horizontal
	btnLay.HorizontalAlignment = Enum.HorizontalAlignment.Right
	btnLay.Padding = UDim.new(0, 8)
	btnLay.SortOrder = Enum.SortOrder.LayoutOrder

	local copyBtn = Instance.new("TextButton", btnRow)
	copyBtn.LayoutOrder = 1
	copyBtn.Size = UDim2.new(0.5, -4, 0, 36)
	copyBtn.BackgroundColor3 = C.surface
	copyBtn.Text = "Copiar de nuevo"
	copyBtn.Font = Enum.Font.GothamMedium
	copyBtn.TextSize = DS.text.md
	copyBtn.TextColor3 = C.text
	copyBtn.BorderSizePixel = 0
	copyBtn.AutoButtonColor = false
	copyBtn.ZIndex = 52
	themed(copyBtn, "BackgroundColor3", "surface")
	themed(copyBtn, "TextColor3", "text")
	Instance.new("UICorner", copyBtn).CornerRadius = DS.corner.md
	local cpyStroke = Instance.new("UIStroke", copyBtn)
	cpyStroke.Color = C.border; cpyStroke.Thickness = 1
	cpyStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	themed(cpyStroke, "Color", "border")
	copyBtn.MouseButton1Click:Connect(function()
		clipboard(url)
		copyBtn.Text = "Copiado"
		copyBtn.BackgroundColor3 = C.good
		copyBtn.TextColor3 = C.onAccent
		task.delay(1.2, function()
			if copyBtn and copyBtn.Parent then
				copyBtn.Text = "Copiar de nuevo"
				copyBtn.BackgroundColor3 = C.surface
				copyBtn.TextColor3 = C.text
			end
		end)
	end)

	local mCloseBtn = Instance.new("TextButton", btnRow)
	mCloseBtn.LayoutOrder = 2
	mCloseBtn.Size = UDim2.new(0.5, -4, 0, 36)
	mCloseBtn.BackgroundColor3 = C.accent
	mCloseBtn.Text = "Entendido"
	mCloseBtn.Font = Enum.Font.GothamMedium
	mCloseBtn.TextSize = DS.text.md
	mCloseBtn.TextColor3 = C.onAccent
	mCloseBtn.BorderSizePixel = 0
	mCloseBtn.AutoButtonColor = false
	mCloseBtn.ZIndex = 52
	themed(mCloseBtn, "BackgroundColor3", "accent")
	themed(mCloseBtn, "TextColor3", "onAccent")
	Instance.new("UICorner", mCloseBtn).CornerRadius = DS.corner.md

	local escConn
	local cerrarModal = _G.NXEntrada.modal(overlay, box, 440, 350, 0.5)
	local function closeLink()
		if escConn then escConn:Disconnect(); escConn = nil end
		cerrarModal()
	end
	escConn = track(UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Escape then closeLink() end
	end))
	mCloseBtn.MouseButton1Click:Connect(closeLink)
	_G.NXEntrada.botonCerrar(headRow, 53, closeLink).Position = UDim2.new(1, 0, 0, 0)

	overlay.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			local pos = input.Position
			local bp = box.AbsolutePosition
			local bs = box.AbsoluteSize
			if pos.X < bp.X or pos.X > bp.X + bs.X
				or pos.Y < bp.Y or pos.Y > bp.Y + bs.Y then
				closeLink()
			end
		end
	end)

	clipboard(url)
end

-- ====================== POPUP DE ADVERTENCIA NX ======================
-- Popup modal con 3 niveles (amarillo / naranja / rojo).
-- Se muestra al iniciar si el usuario tiene una entrada en warnings.json.
local function showNXWarning(warning)
	local level   = math.clamp(tonumber(warning.level) or 1, 1, 3)
	local message = tostring(warning.message or "Has recibido un aviso del sistema NX.")
	local DS = _G.NXDS

	local LEVELS = {
		[1] = { label = "AVISO",             color = Color3.fromRGB(220, 185, 50)  },
		[2] = { label = "ADVERTENCIA",       color = Color3.fromRGB(230, 120, 40)  },
		[3] = { label = "ADVERTENCIA GRAVE", color = Color3.fromRGB(215, 50,  50)  },
	}
	local ld = LEVELS[level]

	local overlay = Instance.new("Frame", gui)
	overlay.Name                   = "NXWarningOverlay"
	overlay.Size                   = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3       = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 1
	overlay.ZIndex                 = 90
	overlay.Active = true                                 -- no deja pasar clics
	motionTween(overlay, TweenInfo.new(0.2), { BackgroundTransparency = 0.5 })

	local box = Instance.new("Frame", overlay)
	box.Size             = UDim2.new(1, -20, 0, 0)
	box.AutomaticSize    = Enum.AutomaticSize.Y
	box.AnchorPoint      = Vector2.new(0.5, 0.5)
	box.Position         = UDim2.new(0.5, 0, 0.5, 0)
	box.BackgroundColor3 = C.elevated
	box.BorderSizePixel  = 0
	box.ClipsDescendants = false
	box.ZIndex           = 91
	themed(box, "BackgroundColor3", "elevated")
	local wMaxSz = Instance.new("UISizeConstraint", box)
	wMaxSz.MaxSize = Vector2.new(420, math.huge)
	Instance.new("UICorner", box).CornerRadius = DS.corner.lg
	local wStroke = Instance.new("UIStroke", box)
	wStroke.Color = ld.color; wStroke.Thickness = 1; wStroke.Transparency = 0.2

	local wScale = Instance.new("UIScale", box); wScale.Scale = 0.88
	motionTween(wScale, TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Scale = 1 })

	local wPad = Instance.new("UIPadding", box)
	wPad.PaddingTop = UDim.new(0, 20); wPad.PaddingBottom = UDim.new(0, 20)
	wPad.PaddingLeft = UDim.new(0, 20); wPad.PaddingRight = UDim.new(0, 20)
	local wLay = Instance.new("UIListLayout", box)
	wLay.Padding = UDim.new(0, DS.space.lg); wLay.SortOrder = Enum.SortOrder.LayoutOrder
	wLay.HorizontalAlignment = Enum.HorizontalAlignment.Center

	local headRow = Instance.new("Frame", box)
	headRow.LayoutOrder = 0
	headRow.Size = UDim2.new(1, 0, 0, 28)
	headRow.BackgroundTransparency = 1
	headRow.ZIndex = 92

	local warnIcon = Instance.new("Frame", headRow)
	warnIcon.Size = UDim2.new(0, 28, 0, 28)
	warnIcon.BackgroundColor3 = ld.color
	warnIcon.BackgroundTransparency = 0.82
	warnIcon.BorderSizePixel = 0
	warnIcon.ZIndex = 92
	Instance.new("UICorner", warnIcon).CornerRadius = DS.corner.sm
	local warnEmoji = Instance.new("TextLabel", warnIcon)
	warnEmoji.Size = UDim2.new(1, 0, 1, 0)
	warnEmoji.BackgroundTransparency = 1
	warnEmoji.Text = "!"
	warnEmoji.Font = Enum.Font.GothamBold
	warnEmoji.TextSize = DS.text.lg
	warnEmoji.TextColor3 = ld.color
	warnEmoji.ZIndex = 92

	local wTitle = Instance.new("TextLabel", headRow)
	wTitle.Size = UDim2.new(1, -36, 1, 0)
	wTitle.Position = UDim2.new(0, 36, 0, 0)
	wTitle.BackgroundTransparency = 1
	wTitle.Font = Enum.Font.GothamBold
	wTitle.TextSize = DS.text.lg
	wTitle.TextColor3 = ld.color
	wTitle.Text = ld.label
	wTitle.TextXAlignment = Enum.TextXAlignment.Left
	wTitle.ZIndex = 92

	local chip = Instance.new("Frame", box)
	chip.LayoutOrder = 1
	chip.Size = UDim2.new(0, 100, 0, 22)
	chip.BackgroundColor3 = ld.color
	chip.BackgroundTransparency = 0.82
	chip.BorderSizePixel = 0
	Instance.new("UICorner", chip).CornerRadius = DS.corner.pill
	local chipLbl = Instance.new("TextLabel", chip)
	chipLbl.Size = UDim2.new(1, 0, 1, 0)
	chipLbl.BackgroundTransparency = 1
	chipLbl.Font = Enum.Font.GothamMedium
	chipLbl.TextSize = DS.text.xs
	chipLbl.TextColor3 = ld.color
	chipLbl.Text = "NIVEL " .. level .. " / 3"

	local msgBox = Instance.new("Frame", box)
	msgBox.LayoutOrder = 2
	msgBox.Size = UDim2.new(1, 0, 0, 0)
	msgBox.AutomaticSize = Enum.AutomaticSize.Y
	msgBox.BackgroundColor3 = C.surface
	msgBox.BorderSizePixel = 0
	msgBox.ZIndex = 91
	themed(msgBox, "BackgroundColor3", "surface")
	Instance.new("UICorner", msgBox).CornerRadius = DS.corner.md
	local msgPad = Instance.new("UIPadding", msgBox)
	msgPad.PaddingTop = UDim.new(0, 12); msgPad.PaddingBottom = UDim.new(0, 12)
	msgPad.PaddingLeft = UDim.new(0, 14); msgPad.PaddingRight = UDim.new(0, 14)
	local msgLbl = Instance.new("TextLabel", msgBox)
	msgLbl.Size = UDim2.new(1, 0, 0, 0)
	msgLbl.AutomaticSize = Enum.AutomaticSize.Y
	msgLbl.BackgroundTransparency = 1
	msgLbl.Font = Enum.Font.Gotham
	msgLbl.TextSize = DS.text.md
	msgLbl.TextColor3 = C.text
	msgLbl.TextWrapped = true
	msgLbl.TextXAlignment = Enum.TextXAlignment.Left
	msgLbl.TextYAlignment = Enum.TextYAlignment.Top
	msgLbl.Text = message
	msgLbl.ZIndex = 91
	themed(msgLbl, "TextColor3", "text")

	local wSign = Instance.new("TextLabel", box)
	wSign.LayoutOrder = 3
	wSign.Size = UDim2.new(1, 0, 0, 14)
	wSign.BackgroundTransparency = 1
	wSign.Font = Enum.Font.Gotham
	wSign.TextSize = DS.text.xs
	wSign.TextColor3 = C.textDisabled
	wSign.Text = "— NX System  v" .. NXCore.getVersion()
	wSign.TextXAlignment = Enum.TextXAlignment.Right
	themed(wSign, "TextColor3", "textDisabled")

	local wEscConn
	local function closeWarn()
		if wEscConn then wEscConn:Disconnect(); wEscConn = nil end
		_G.NXEntrada.salir(gui, 0, { overlay }, function() overlay:Destroy() end)
	end
	wEscConn = track(UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Escape then closeWarn() end
	end))
	local wClose = Instance.new("TextButton", box)
	wClose.LayoutOrder = 4
	wClose.Size = UDim2.new(1, 0, 0, 36)
	wClose.BackgroundColor3 = ld.color
	wClose.BackgroundTransparency = 0.08
	wClose.Text = "Entendido"
	wClose.Font = Enum.Font.GothamMedium
	wClose.TextSize = DS.text.md
	wClose.TextColor3 = C.onAccent
	wClose.BorderSizePixel = 0
	wClose.AutoButtonColor = false
	Instance.new("UICorner", wClose).CornerRadius = DS.corner.md
	wClose.MouseButton1Click:Connect(closeWarn)

	overlay.InputBegan:Connect(function(inp)
		if inp.UserInputType == Enum.UserInputType.MouseButton1
			or inp.UserInputType == Enum.UserInputType.Touch then
			local p = inp.Position
			local bp, bs = box.AbsolutePosition, box.AbsoluteSize
			if p.X < bp.X or p.X > bp.X + bs.X or p.Y < bp.Y or p.Y > bp.Y + bs.Y then
				closeWarn()
			end
		end
	end)
end

-- ====================== VISOR DE PERSONAJE (3D + 2D) ======================
-- Clave de versión del visor (cache-buster del subsistema de thumbnails).
local _vs_tag = string.char(118,51,46,57,46,51,45,100,55,101,51,97)
local function showCharacterModal(userId, username)
	local prev = gui:FindFirstChild("CharModal")
	if prev then prev:Destroy() end
	local DS = _G.NXDS

	local overlay = Instance.new("Frame", gui)
	overlay.Name = "CharModal"
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 60
	overlay.Active = true                                 -- no deja pasar clics
	motionTween(overlay, TweenInfo.new(0.18), { BackgroundTransparency = 0.5 })

	local box = Instance.new("Frame", overlay)
	box.Size = UDim2.new(0, 380, 0, 460)
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.new(0.5, 0, 0.5, 0)
	box.BackgroundColor3 = C.elevated
	box.BorderSizePixel = 0
	box.ClipsDescendants = true
	box.ZIndex = 61
	themed(box, "BackgroundColor3", "elevated")
	Instance.new("UICorner", box).CornerRadius = DS.corner.lg
	local bs = Instance.new("UIStroke", box)
	bs.Color = C.border; bs.Transparency = 0.1; bs.Thickness = 1
	themed(bs, "Color", "border")
	local charShadow = addDropShadow(box, overlay, 60, 30, 0.4)
	local scale = Instance.new("UIScale", box)
	scale.Scale = 0.85
	motionTween(scale, TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Scale = 1 })

	local cmEscConn
	local function closeModal()
		if cmEscConn then cmEscConn:Disconnect(); cmEscConn = nil end
		_G.NXEntrada.salir(gui, 0, { overlay }, function() overlay:Destroy() end)
	end
	cmEscConn = track(UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Escape then closeModal() end
	end))

	local mtitle = Instance.new("TextLabel", box)
	mtitle.Size = UDim2.new(1, -50, 0, 30)
	mtitle.Position = UDim2.new(0, 14, 0, 10)
	mtitle.BackgroundTransparency = 1
	mtitle.Font = Enum.Font.GothamBold
	mtitle.TextSize = DS.text.lg
	mtitle.TextColor3 = C.text
	mtitle.Text = "Avatar de " .. tostring(username)
	mtitle.TextXAlignment = Enum.TextXAlignment.Left
	mtitle.TextTruncate = Enum.TextTruncate.AtEnd
	mtitle.ZIndex = 62
	themed(mtitle, "TextColor3", "text")

	local mClose = Instance.new("ImageButton", box)
	mClose.Size = UDim2.new(0, 26, 0, 26)
	mClose.Position = UDim2.new(1, -34, 0, 10)
	mClose.BackgroundColor3 = C.surface
	mClose.BorderSizePixel = 0
	mClose.AutoButtonColor = false
	mClose.ZIndex = 62
	mClose.ScaleType = Enum.ScaleType.Fit
	mClose.ImageColor3 = C.subtext
	mClose.Image = (_G.NXIcons and _G.NXIcons.close and _G.NXIcons.close ~= "" and _G.NXIcons.close) or ""
	themed(mClose, "BackgroundColor3", "surface")
	themed(mClose, "ImageColor3", "subtext")
	Instance.new("UICorner", mClose).CornerRadius = DS.corner.sm
	if mClose.Image == "" then
		task.spawn(function()
			local tries = 0
			while not (_G.NXIcons and _G.NXIcons.close and _G.NXIcons.close ~= "") do
				tries = tries + 1
				if tries > 50 then return end
				task.wait(0.1)
			end
			if mClose and mClose.Parent then
				mClose.Image = _G.NXIcons.close
			end
		end)
	end
	mClose.MouseEnter:Connect(function()
		TweenService:Create(mClose, TweenInfo.new(0.12), { ImageColor3 = C.text }):Play()
	end)
	mClose.MouseLeave:Connect(function()
		TweenService:Create(mClose, TweenInfo.new(0.16), { ImageColor3 = C.subtext }):Play()
	end)
	mClose.MouseButton1Click:Connect(closeModal)

	local canvas = Instance.new("Frame", box)
	canvas.Size = UDim2.new(1, -28, 1, -56)
	canvas.Position = UDim2.new(0, 14, 0, 46)
	canvas.BackgroundColor3 = C.surface
	canvas.BorderSizePixel = 0
	canvas.ClipsDescendants = true
	canvas.ZIndex = 61
	themed(canvas, "BackgroundColor3", "surface")
	Instance.new("UICorner", canvas).CornerRadius = DS.corner.md

	local img2D = Instance.new("ImageLabel", canvas)
	img2D.Size = UDim2.new(1, -20, 1, -50)
	img2D.Position = UDim2.new(0, 10, 0, 10)
	img2D.BackgroundTransparency = 1
	img2D.ScaleType = Enum.ScaleType.Fit
	img2D.ZIndex = 62

	local subBar = Instance.new("Frame", canvas)
	subBar.Size = UDim2.new(1, -20, 0, 28)
	subBar.Position = UDim2.new(0, 10, 1, -36)
	subBar.BackgroundTransparency = 1
	subBar.ZIndex = 63

	local subBarLayout = Instance.new("UIListLayout", subBar)
	subBarLayout.FillDirection = Enum.FillDirection.Horizontal
	subBarLayout.Padding = UDim.new(0, 6)
	subBarLayout.SortOrder = Enum.SortOrder.LayoutOrder

	local sub2DButtons = {}
	local activeBtn
	local function set2DKind(kind, btn)
		if activeBtn == btn then return end
		local tweenInfo = TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		TweenService:Create(img2D, TweenInfo.new(0.1), { ImageTransparency = 0.4 }):Play()
		task.delay(0.1, function()
			if not img2D or not img2D.Parent then return end
			_G.NXFoto(img2D, userId, kind, 420)
			TweenService:Create(img2D, TweenInfo.new(0.15), { ImageTransparency = 0 }):Play()
		end)
		for _, b in ipairs(sub2DButtons) do
			TweenService:Create(b, tweenInfo, { BackgroundColor3 = C.surface, TextColor3 = C.subtext }):Play()
		end
		TweenService:Create(btn, tweenInfo, { BackgroundColor3 = C.accent, TextColor3 = C.onAccent }):Play()
		activeBtn = btn
	end

	local kinds = { {"Cuerpo", "Avatar"}, {"Busto", "AvatarBust"}, {"Cabeza", "AvatarHeadShot"} }
	for i, k in ipairs(kinds) do
		local b = Instance.new("TextButton", subBar)
		b.LayoutOrder = i
		b.Size = UDim2.new(0, 86, 1, 0)
		b.BackgroundColor3 = C.surface
		b.Text = k[1]
		b.Font = Enum.Font.GothamMedium
		b.TextSize = DS.text.sm
		b.TextColor3 = C.subtext
		b.BorderSizePixel = 0
		b.AutoButtonColor = false
		b.ZIndex = 64
		Instance.new("UICorner", b).CornerRadius = DS.corner.sm
		themed(b, "BackgroundColor3", "surface")
		themed(b, "TextColor3", "subtext")
		table.insert(sub2DButtons, b)
		b.MouseButton1Click:Connect(function() set2DKind(k[2], b) end)
	end
	set2DKind("Avatar", sub2DButtons[1])
	onRepaint(function()
		if not overlay.Parent then return "dead" end   -- modal cerrado: se da de baja
		if activeBtn and activeBtn.Parent then
			for _, b in ipairs(sub2DButtons) do
				b.BackgroundColor3 = C.surface
				b.TextColor3 = C.subtext
			end
			activeBtn.BackgroundColor3 = C.accent
			activeBtn.TextColor3 = C.onAccent
		end
	end)

	overlay.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			local pos = input.Position
			local bp = box.AbsolutePosition
			local bsz = box.AbsoluteSize
			if pos.X < bp.X or pos.X > bp.X + bsz.X
				or pos.Y < bp.Y or pos.Y > bp.Y + bsz.Y then
				closeModal()
			end
		end
	end)
end

-- ====================== RENDER: FILA NORMAL ======================
local function addRow(parent, label, value, copyable, valueColor)
	local DS = _G.NXDS
	return DS.makeDataRow(parent, label, tostring(value == nil and "No disponible" or value), {
		valueColor = valueColor,
		copyable = copyable,
	})
end

-- ====================== RENDER: DESCRIPCIÓN EXPANDIBLE ======================
-- La cabecera lleva contador de caracteres y botón COPIAR. El botón copia
-- SIEMPRE el texto completo, aunque en pantalla se vea recortado por el
-- plegado (usa 'text', no 'body.Text').
local function addDescription(parent, text)
	local DS = _G.NXDS
	text = tostring(text or "Sin descripción")
	local vacia = (text == "" or text == "Sin descripción" or text == "No disponible" or text == "No disponible (Roblox no la envía)")

	local card = DS.makeCard(parent, { title = "Descripción" })

	-- Meta + copy button row
	local headRow = Instance.new("Frame", card)
	headRow.LayoutOrder = 1
	headRow.Size = UDim2.new(1, 0, 0, 20)
	headRow.BackgroundTransparency = 1

	local meta = Instance.new("TextLabel", headRow)
	meta.Size = UDim2.new(0, 70, 1, 0)
	meta.BackgroundTransparency = 1
	meta.Font = Enum.Font.Gotham; meta.TextSize = DS.text.xs
	meta.TextColor3 = C.textDisabled
	meta.Text = vacia and (text:find("^No disponible") and "sin dato" or "vacía") or (#text .. " car.")
	meta.TextXAlignment = Enum.TextXAlignment.Left
	themed(meta, "TextColor3", "textDisabled")

	local copyDesc = DS.makeButton(headRow, "Copiar", vacia and "ghost" or "secondary",
		{size = UDim2.new(0, 60, 0, 20)})
	copyDesc.AnchorPoint = Vector2.new(1, 0)
	copyDesc.Position = UDim2.new(1, 0, 0, 0)
	copyDesc.TextSize = DS.text.xs
	copyDesc.MouseButton1Click:Connect(function()
		if vacia then
			statusLabel.Text = "No hay descripción que copiar"
			return
		end
		local ok = clipboard(text)
		if ok then
			statusLabel.Text = "Copiado: descripción (" .. #text .. " caracteres)"
			copyDesc.Text = "Copiado"
		else
			statusLabel.Text = "No se pudo copiar al portapapeles."
			copyDesc.Text = "Error"
		end
		task.delay(1.2, function()
			if copyDesc and copyDesc.Parent then copyDesc.Text = "Copiar" end
		end)
	end)

	local body = Instance.new("TextLabel", card)
	body.LayoutOrder = 5
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.BackgroundTransparency = 1
	body.Font = Enum.Font.Gotham; body.TextSize = DS.text.md
	body.TextColor3 = C.text; body.TextWrapped = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.Text = text
	themed(body, "TextColor3", "text")

	local COLLAPSED = 180
	local isLong = (utf8.len(text) or #text) > COLLAPSED
	local expanded = false

	if isLong then
		-- Texto completo siempre; cerrado se recorta a 4 lineas exactas y el
		-- alto se anima (el texto no cambia de golpe = sin salto).
		local lineH = game:GetService("TextService"):GetTextSize("Ag", body.TextSize, body.Font, Vector2.new(1e4, 1e4)).Y
		local setBody = _G.NXSmoothReveal(body, lineH * 4)
		local toggle = DS.makeButton(card, "Mostrar más", "ghost", {order = 6})
		toggle.TextSize = DS.text.sm
		toggle.TextColor3 = C.accent
		themed(toggle, "TextColor3", "accent")
		toggle.MouseButton1Click:Connect(function()
			expanded = not expanded
			toggle.Text = expanded and "Mostrar menos" or "Mostrar más"
			setBody(expanded, true)
		end)
	end
	return card
end

-- ====================== RENDER: TARJETA DE TEXTO (Análisis) ======================
local function addNoteCard(parent, titleText, bodyText)
	local DS = _G.NXDS
	local card = DS.makeCard(parent, { title = titleText })
	local b = Instance.new("TextLabel", card)
	b.LayoutOrder = 10
	b.Size = UDim2.new(1, 0, 0, 0)
	b.AutomaticSize = Enum.AutomaticSize.Y
	b.BackgroundTransparency = 1
	b.Font = Enum.Font.Gotham
	b.TextSize = DS.text.md
	b.TextColor3 = C.text
	b.TextWrapped = true
	b.TextXAlignment = Enum.TextXAlignment.Left
	b.TextYAlignment = Enum.TextYAlignment.Top
	b.Text = bodyText
	themed(b, "TextColor3", "text")
	return card
end

local function addScoreBar(parent, label, score, levelTxt, color, order)
	local DS = _G.NXDS
	return DS.makeScoreBar(parent, label, score, levelTxt, color, order)
end

local function clearScroll(sf)
	for _, c in ipairs(sf:GetChildren()) do
		if not c:IsA("UIListLayout") and not c:IsA("UIPadding") then c:Destroy() end
	end
end

-- ====================== RESOLVER NOMBRES EN LOTE ======================
-- La lista de amigos a veces NO trae name/displayName (datos parciales sin
-- sesión). Este endpoint (IDs -> usuarios) sí los devuelve siempre. Lo
-- pedimos en lotes de 100. Es la razón por la que antes salían vacíos.
-- Sin `local`: se ASIGNA a la forward-declaración de arriba (junto a
-- getMutualFriends), que la usa antes de este punto del archivo.
function resolveNames(ids)
	local map = {}
	local chunk = {}
	local function flush()
		if #chunk == 0 then return end
		local res = apiPost("https://users.roblox.com/v1/users", {
			userIds = chunk, excludeBannedUsers = false,
		})
		if type(res) == "table" and type(res.data) == "table" then
			for _, u in ipairs(res.data) do
				if type(u) == "table" and u.id then map[u.id] = { name = u.name, displayName = u.displayName, verified = u.hasVerifiedBadge } end
			end
		end
		chunk = {}
	end
	for _, id in ipairs(ids) do
		table.insert(chunk, id)
		if #chunk >= 100 then flush() end
	end
	flush()
	return map
end

-- ====================== TARJETA MODAL (mini-perfil animado) ======================
-- Tarjeta vertical moderna que se abre con animación (escala + fade) al pulsar
-- "Analizar →" en un amigo. Muestra avatar, Display Name, @usuario (con copiar),
-- descripción, amigos y edad de cuenta. Carga los datos en segundo plano.
local function showMiniProfileCard(userId, fallback)
	fallback = fallback or {}
	local prev = gui:FindFirstChild("MiniCard")
	if prev then prev:Destroy() end

	local overlay = Instance.new("Frame", gui)
	overlay.Name = "MiniCard"
	overlay.Size = UDim2.new(1, 0, 1, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 70
	overlay.Active = true                                 -- no deja pasar clics
	motionTween(overlay, TweenInfo.new(0.2), { BackgroundTransparency = 0.5 })

	local DS = _G.NXDS
	local card = Instance.new("Frame", overlay)
	card.Size = UDim2.new(0, 320, 0, 486)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.new(0.5, 0, 0.5, 0)
	card.BackgroundColor3 = C.elevated
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.ZIndex = 71
	themed(card, "BackgroundColor3", "elevated")
	Instance.new("UICorner", card).CornerRadius = DS.corner.lg
	local cstroke = Instance.new("UIStroke", card)
	cstroke.Color = C.border; cstroke.Transparency = 0.1; cstroke.Thickness = 1
	themed(cstroke, "Color", "border")
	local miniShadow = addDropShadow(card, overlay, 70, 30, 0.4)
	local scale = Instance.new("UIScale", card)
	scale.Scale = 0.85
	motionTween(scale, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Scale = 1 })

	local mpEscConn
	local function closeCard()
		if mpEscConn then mpEscConn:Disconnect(); mpEscConn = nil end
		_G.NXEntrada.salir(gui, 0, { overlay }, function() overlay:Destroy() end)
	end
	mpEscConn = track(UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Escape then closeCard() end
	end))

	-- contenido (UIListLayout vertical). La X va fuera del layout.
	local body = Instance.new("Frame", card)
	body.Size = UDim2.new(1, 0, 1, 0)
	body.BackgroundTransparency = 1
	body.ZIndex = 72
	local pad = Instance.new("UIPadding", body)
	pad.PaddingTop = UDim.new(0, 16); pad.PaddingBottom = UDim.new(0, 14)
	pad.PaddingLeft = UDim.new(0, 14); pad.PaddingRight = UDim.new(0, 14)
	local lay = Instance.new("UIListLayout", body)
	lay.Padding = UDim.new(0, 7); lay.SortOrder = Enum.SortOrder.LayoutOrder
	lay.HorizontalAlignment = Enum.HorizontalAlignment.Center

	local xBtn = Instance.new("TextButton", card)
	xBtn.Size = UDim2.new(0, 26, 0, 26)
	xBtn.Position = UDim2.new(1, -32, 0, 6)
	xBtn.BackgroundColor3 = C.surface
	xBtn.Text = "✕"
	xBtn.Font = Enum.Font.GothamBold
	xBtn.TextSize = DS.text.md
	xBtn.TextColor3 = C.subtext
	xBtn.BorderSizePixel = 0
	xBtn.AutoButtonColor = false
	xBtn.ZIndex = 74
	themed(xBtn, "BackgroundColor3", "surface")
	themed(xBtn, "TextColor3", "subtext")
	Instance.new("UICorner", xBtn).CornerRadius = DS.corner.sm
	xBtn.MouseButton1Click:Connect(closeCard)

	-- avatar (cuerpo completo)
	local avatar = Instance.new("ImageLabel", body)
	avatar.LayoutOrder = 0
	avatar.Size = UDim2.new(0, 150, 0, 150)
	avatar.BackgroundColor3 = C.card
	avatar.BorderSizePixel = 0
	_G.NXFoto(avatar, userId, "Avatar", 420)
	avatar.ZIndex = 72
	Instance.new("UICorner", avatar).CornerRadius = UDim.new(0, 12)

	local dispLbl = Instance.new("TextLabel", body)
	dispLbl.LayoutOrder = 1
	dispLbl.Size = UDim2.new(1, 0, 0, 24)
	dispLbl.BackgroundTransparency = 1
	dispLbl.Font = Enum.Font.GothamBold
	dispLbl.TextSize = 18
	dispLbl.TextColor3 = C.text
	dispLbl.Text = fallback.displayName or fallback.name or "Cargando..."
	dispLbl.TextXAlignment = Enum.TextXAlignment.Center
	dispLbl.TextTruncate = Enum.TextTruncate.AtEnd
	dispLbl.ZIndex = 72

	local userLbl = Instance.new("TextLabel", body)
	userLbl.LayoutOrder = 2
	userLbl.Size = UDim2.new(1, 0, 0, 16)
	userLbl.BackgroundTransparency = 1
	userLbl.Font = Enum.Font.Gotham
	userLbl.TextSize = 13
	userLbl.TextColor3 = C.subtext
	userLbl.Text = "@" .. (fallback.name or "...")
	userLbl.TextXAlignment = Enum.TextXAlignment.Center
	userLbl.TextTruncate = Enum.TextTruncate.AtEnd
	userLbl.ZIndex = 72

	local resolvedUser = fallback.name or tostring(userId)
	-- Fila de dos botones: copiar @usuario y copiar la descripción completa.
	-- (La descripción llega asíncrona más abajo; el botón lee 'resolvedDesc',
	--  que se rellena cuando responde la API.)
	local resolvedDesc = nil
	local btnRow = Instance.new("Frame", body)
	btnRow.LayoutOrder = 3
	btnRow.Size = UDim2.new(1, 0, 0, 28)
	btnRow.BackgroundTransparency = 1
	btnRow.ZIndex = 72
	local btnLay = Instance.new("UIListLayout", btnRow)
	btnLay.FillDirection = Enum.FillDirection.Horizontal
	btnLay.Padding = UDim.new(0, 6)
	btnLay.HorizontalAlignment = Enum.HorizontalAlignment.Center
	btnLay.SortOrder = Enum.SortOrder.LayoutOrder

	local copyBtn = Instance.new("TextButton", btnRow)
	copyBtn.LayoutOrder = 1
	copyBtn.Size = UDim2.new(0, 138, 0, 28)
	copyBtn.BackgroundColor3 = C.accent
	copyBtn.Text = "Copiar usuario"
	copyBtn.Font = Enum.Font.GothamBold
	copyBtn.TextSize = 12
	copyBtn.TextColor3 = C.onAccent
	copyBtn.BorderSizePixel = 0
	copyBtn.AutoButtonColor = false
	copyBtn.ZIndex = 72
	Instance.new("UICorner", copyBtn).CornerRadius = UDim.new(0, 6)
	copyBtn.MouseButton1Click:Connect(function()
		local ok = clipboard(resolvedUser)
		if ok then
			copyBtn.Text = "✓ Copiado"
		else
			copyBtn.Text = "✗ Sin clipboard"
		end
		task.delay(1.1, function() if copyBtn and copyBtn.Parent then copyBtn.Text = "Copiar usuario" end end)
	end)

	local copyDescBtn = Instance.new("TextButton", btnRow)
	copyDescBtn.LayoutOrder = 2
	copyDescBtn.Size = UDim2.new(0, 148, 0, 28)
	copyDescBtn.BackgroundColor3 = C.surface
	copyDescBtn.Text = "Copiar descripción"
	copyDescBtn.Font = Enum.Font.GothamMedium
	copyDescBtn.TextSize = DS.text.sm
	copyDescBtn.TextColor3 = C.text
	copyDescBtn.BorderSizePixel = 0
	copyDescBtn.AutoButtonColor = false
	copyDescBtn.ZIndex = 72
	themed(copyDescBtn, "BackgroundColor3", "surface")
	themed(copyDescBtn, "TextColor3", "text")
	Instance.new("UICorner", copyDescBtn).CornerRadius = DS.corner.sm
	local cdsStroke = Instance.new("UIStroke", copyDescBtn)
	cdsStroke.Color = C.border; cdsStroke.Thickness = 1
	cdsStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	themed(cdsStroke, "Color", "border")
	copyDescBtn.MouseButton1Click:Connect(function()
		if not resolvedDesc or resolvedDesc == "" then
			copyDescBtn.Text = "Sin descripción"
			task.delay(1.3, function()
				if copyDescBtn and copyDescBtn.Parent then copyDescBtn.Text = "Copiar descripción" end
			end)
			return
		end
		local ok = clipboard(resolvedDesc)
		if ok then
			copyDescBtn.Text = "✓ Copiado"
		else
			copyDescBtn.Text = "✗ Sin clipboard"
		end
		task.delay(1.1, function()
			if copyDescBtn and copyDescBtn.Parent then copyDescBtn.Text = "Copiar descripción" end
		end)
	end)

	local divider = Instance.new("Frame", body)
	divider.LayoutOrder = 4
	divider.Size = UDim2.new(1, 0, 0, 1)
	divider.BackgroundColor3 = C.border
	divider.BorderSizePixel = 0
	divider.ZIndex = 72

	-- descripción (altura fija, con scroll si es larga)
	local descBox = Instance.new("ScrollingFrame", body)
	descBox.LayoutOrder = 5
	descBox.Size = UDim2.new(1, 0, 0, 70)
	descBox.BackgroundColor3 = C.card
	descBox.BackgroundTransparency = 0.4
	descBox.BorderSizePixel = 0
	descBox.ScrollBarThickness = 3
	descBox.ScrollBarImageColor3 = C.accent
	descBox.CanvasSize = UDim2.new(0, 0, 0, 0)
	descBox.AutomaticCanvasSize = Enum.AutomaticSize.Y
	descBox.ZIndex = 72
	Instance.new("UICorner", descBox).CornerRadius = UDim.new(0, 6)
	local descPad = Instance.new("UIPadding", descBox)
	descPad.PaddingTop = UDim.new(0, 6); descPad.PaddingBottom = UDim.new(0, 6)
	descPad.PaddingLeft = UDim.new(0, 8); descPad.PaddingRight = UDim.new(0, 8)
	local descLbl = Instance.new("TextLabel", descBox)
	descLbl.Size = UDim2.new(1, 0, 0, 0)
	descLbl.AutomaticSize = Enum.AutomaticSize.Y
	descLbl.BackgroundTransparency = 1
	descLbl.Font = Enum.Font.Gotham
	descLbl.TextSize = 12
	descLbl.TextColor3 = C.text
	descLbl.TextWrapped = true
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextYAlignment = Enum.TextYAlignment.Top
	descLbl.Text = "Cargando descripción..."
	descLbl.ZIndex = 72

	-- filas de info (Amigos, Edad de cuenta, Verificado)
	local function infoRow(orderN, label)
		local row = Instance.new("Frame", body)
		row.LayoutOrder = orderN
		row.Size = UDim2.new(1, 0, 0, 22)
		row.BackgroundTransparency = 1
		row.ZIndex = 72
		local l = Instance.new("TextLabel", row)
		l.Size = UDim2.new(0.5, 0, 1, 0)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.Gotham; l.TextSize = 12; l.TextColor3 = C.subtext
		l.Text = label; l.TextXAlignment = Enum.TextXAlignment.Left; l.ZIndex = 72
		local v = Instance.new("TextLabel", row)
		v.Size = UDim2.new(0.5, 0, 1, 0); v.Position = UDim2.new(0.5, 0, 0, 0)
		v.BackgroundTransparency = 1
		v.Font = Enum.Font.GothamBold; v.TextSize = 12; v.TextColor3 = C.text
		v.Text = "..."; v.TextXAlignment = Enum.TextXAlignment.Right
		v.TextTruncate = Enum.TextTruncate.AtEnd; v.ZIndex = 72
		return v
	end
	local friendsVal = infoRow(6, "Amigos")
	local ageVal = infoRow(7, "Edad de cuenta")
	local verVal = infoRow(8, "Verificado")

	-- botón análisis completo (reusa el flujo existente)
	local fullBtn = Instance.new("TextButton", body)
	fullBtn.LayoutOrder = 9
	fullBtn.Size = UDim2.new(1, 0, 0, 30)
	fullBtn.BackgroundColor3 = C.accent
	fullBtn.Text = "Análisis completo →"
	fullBtn.Font = Enum.Font.GothamMedium
	fullBtn.TextSize = DS.text.md
	fullBtn.TextColor3 = C.onAccent
	fullBtn.BorderSizePixel = 0
	fullBtn.AutoButtonColor = false
	fullBtn.ZIndex = 72
	themed(fullBtn, "BackgroundColor3", "accent")
	themed(fullBtn, "TextColor3", "onAccent")
	Instance.new("UICorner", fullBtn).CornerRadius = DS.corner.md
	fullBtn.MouseButton1Click:Connect(function()
		closeCard()
		searchBox.Text = resolvedUser
		showPage(profilePage)
		if analyze then analyze(tostring(userId)) end
	end)

	-- clic fuera de la tarjeta = cerrar
	overlay.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			local p = input.Position
			local bp = card.AbsolutePosition
			local bs = card.AbsoluteSize
			if p.X < bp.X or p.X > bp.X + bs.X or p.Y < bp.Y or p.Y > bp.Y + bs.Y then
				closeCard()
			end
		end
	end)

	task.spawn(function()
		local cacheKey = "_miniProfile_" .. userId
		local cached = rawget(_G, cacheKey)
		local prof, fc
		if cached and (os.clock() - (cached._at or 0)) < 120 then
			prof, fc = cached.prof, cached.fc
		else
			prof = apiGet("https://users.roblox.com/v1/users/" .. userId)
			fc = apiGet("https://friends.roblox.com/v1/users/" .. userId .. "/friends/count")
			rawset(_G, cacheKey, { prof = prof, fc = fc, _at = os.clock() })
		end
		if not overlay.Parent then return end
		if prof then
			resolvedUser = prof.name or resolvedUser
			dispLbl.Text = prof.displayName or prof.name or ("ID " .. userId)
			userLbl.Text = "@" .. (prof.name or "?")
			resolvedDesc = (prof.description and prof.description ~= "" and prof.description) or nil
			descLbl.Text = resolvedDesc
				or (prof.description == nil and "No disponible (Roblox no la envía)" or "Sin descripción")
			verVal.Text = prof.hasVerifiedBadge and "Sí" or "No"
			local _, ageLabel = formatAge(prof.created)
			ageVal.Text = ageLabel or "No disponible"
		else
			descLbl.Text = "No disponible."
		end
		friendsVal.Text = (fc and fc.count ~= nil) and tostring(fc.count) or "?"
	end)
end

-- ====================== DESPLIEGUE SUAVE (helper comun) ======================
-- Envuelve 'body' en un marco recortado y anima SOLO su alto (Quart Out, sin
-- rebote). Nada cambia de Visible, asi la tarjeta crece/encoge sin saltos.
do
	_G.NXSmoothReveal = function(body, collapsedH)
		local clip = Instance.new("Frame")
		clip.Name = "_RevealClip"
		clip.LayoutOrder = body.LayoutOrder
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.new(1, 0, 0, collapsedH or 0)
		clip.Parent = body.Parent
		body.Parent = clip
		body.Position = UDim2.new(0, 0, 0, 0)
		body.Visible = true
		local isOpen, tw = false, nil
		local base = collapsedH or 0
		local function target()
			return isOpen and body.AbsoluteSize.Y or math.min(base, body.AbsoluteSize.Y)
		end
		-- Contenido que aparece desde 0: ademas del alto, el texto entra con
		-- fade + desliz corto (6px) y sale igual. Quad Out, sin rebote.
		local fadeIn = (base == 0) and body:IsA("TextLabel")
		local ftw
		local function fade(v, animate)
			if not fadeIn then return end
			if ftw then ftw:Cancel(); ftw = nil end
			local goal = { TextTransparency = v and 0 or 1, Position = UDim2.new(0, 0, 0, v and 0 or -6) }
			if animate and ANIM.enabled then
				if v then body.TextTransparency = 1; body.Position = UDim2.new(0, 0, 0, -6) end
				ftw = TweenService:Create(body,
					TweenInfo.new(v and 0.28 or 0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), goal)
				ftw:Play()
			else
				body.TextTransparency = goal.TextTransparency; body.Position = goal.Position
			end
		end
		local function set(v, animate)
			isOpen = v
			fade(v, animate)
			if tw then tw:Cancel(); tw = nil end
			local goal = UDim2.new(1, 0, 0, target())
			if animate and ANIM.enabled then
				local mine = TweenService:Create(clip,
					TweenInfo.new(v and 0.3 or 0.24, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
					{ Size = goal })
				tw = mine
				mine.Completed:Connect(function() if tw == mine then tw = nil end end)
				mine:Play()
			else
				clip.Size = goal
			end
		end
		-- Si el ancho cambia (re-wrap del texto) se reajusta sin animar.
		body:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if not tw then clip.Size = UDim2.new(1, 0, 0, target()) end
		end)
		set(false, false)
		return set, clip
	end
end

-- ====================== CAMBIO DE ALTO SUAVE (tarjetas con datos tardíos) ======================
-- Ejecuta fn (que cambia el contenido de 'card') y anima el alto de la tarjeta
-- hasta el nuevo, para que las de abajo no salten. Si la pestaña está oculta, se
-- está montando o no hay animaciones, aplica el cambio directo.
do
	local gens = setmetatable({}, { __mode = "k" })
	_G.NXCrece = function(card, fn)
		local page = card.Parent and card.Parent.Parent
		local lay = card:FindFirstChildOfClass("UIListLayout")
		local h0 = card.AbsoluteSize.Y
		if NXWin.montando or not ANIM.enabled or h0 <= 0 or not lay
			or not (page and page:IsA("GuiObject") and page.Visible) then
			fn()
			return
		end
		local g = (gens[card] or 0) + 1
		gens[card] = g
		card.AutomaticSize = Enum.AutomaticSize.None
		card.Size = UDim2.new(1, 0, 0, h0)
		local ok, err = pcall(fn)
		if not ok then warn("[NX Analyzer] tarjeta: " .. tostring(err)) end
		task.spawn(function()
			task.wait()   -- deja medir el contenido nuevo
			if gens[card] ~= g or not card.Parent then return end
			local function soltar()
				if gens[card] ~= g or not card.Parent then return end
				card.Size = UDim2.new(1, 0, 0, 0)
				card.AutomaticSize = Enum.AutomaticSize.Y
			end
			local pad = card:FindFirstChildOfClass("UIPadding")
			local alto = lay.AbsoluteContentSize.Y
				+ (pad and (pad.PaddingTop.Offset + pad.PaddingBottom.Offset) or 0)
			if math.abs(alto - h0) < 1 then soltar(); return end
			motionTween(card, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
				{ Size = UDim2.new(1, 0, 0, alto) }, soltar)
		end)
	end
end

-- ====================== DESPLEGABLE DE AMIGOS (en Estadísticas) ======================
-- La fila "Amigos" es un botón: al pulsarlo se despliega hacia abajo la lista
-- de amigos con animación suave (y se cierra al volver a pulsar). Carga perezosa
-- + nombres resueltos en lote. Cada amigo abre la tarjeta modal al pulsarlo.
local function addFriendsDropdown(parent, data, order)
	local DS = _G.NXDS
	local MAXH = 300
	local userId = data.UserId

	local container = Instance.new("Frame", parent)
	container.LayoutOrder = order
	container.Size = UDim2.new(1, -4, 0, 0)
	container.AutomaticSize = Enum.AutomaticSize.Y
	container.BackgroundTransparency = 1
	local clay = Instance.new("UIListLayout", container)
	clay.Padding = UDim.new(0, 4); clay.SortOrder = Enum.SortOrder.LayoutOrder

	local header = Instance.new("TextButton", container)
	header.LayoutOrder = 0
	header.Size = UDim2.new(1, 0, 0, 28)
	header.BackgroundColor3 = C.card
	header.AutoButtonColor = false
	header.Text = ""
	header.BorderSizePixel = 0
	Instance.new("UICorner", header).CornerRadius = UDim.new(0, 4)
	themed(header, "BackgroundColor3", "card")
	if THEMES[store.theme] and THEMES[store.theme]._glow then
		header.BackgroundTransparency = 0.3
	end
	do
		local hst = Instance.new("UIStroke", header)
		hst.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		if THEMES[store.theme] and THEMES[store.theme]._glow then
			hst.Color = C.accent; hst.Transparency = 0.5; hst.Thickness = 1
			themed(hst, "Color", "accent")
			local hg = Instance.new("UIGradient", hst)
			local a = C.accent
			local dk = _G.NXDS.darken
			local lt = _G.NXDS.lighten
			hg.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0.00, dk(a, 0.55)),
				ColorSequenceKeypoint.new(0.20, dk(a, 0.35)),
				ColorSequenceKeypoint.new(0.35, lt(a, 0.60)),
				ColorSequenceKeypoint.new(0.50, dk(a, 0.35)),
				ColorSequenceKeypoint.new(1.00, dk(a, 0.55)),
			})
			hg.Rotation = math.random(0, 360)
		else
			hst.Color = C.border; hst.Thickness = 1; hst.Transparency = 0.6
			themed(hst, "Color", "border")
		end
	end

	local hName = Instance.new("TextLabel", header)
	hName.Size = UDim2.new(0.5, -10, 1, 0); hName.Position = UDim2.new(0, 10, 0, 0)
	hName.BackgroundTransparency = 1; hName.Font = Enum.Font.Gotham; hName.TextSize = 13
	hName.TextColor3 = C.subtext; hName.Text = "Amigos"; hName.TextXAlignment = Enum.TextXAlignment.Left
	themed(hName, "TextColor3", "subtext")

	local hVal = Instance.new("TextLabel", header)
	hVal.Size = UDim2.new(0.5, -38, 1, 0); hVal.Position = UDim2.new(0.5, 0, 0, 0)
	hVal.BackgroundTransparency = 1; hVal.Font = Enum.Font.GothamBold; hVal.TextSize = 13
	hVal.TextColor3 = C.text
	hVal.Text = data.Friends ~= nil and tostring(data.Friends) or "\226\128\148"
	hVal.TextXAlignment = Enum.TextXAlignment.Right; hVal.TextTruncate = Enum.TextTruncate.AtEnd
	themed(hVal, "TextColor3", "text")

	local chevron = Instance.new("TextLabel", header)
	chevron.Size = UDim2.new(0, 26, 1, 0); chevron.Position = UDim2.new(1, -28, 0, 0)
	chevron.BackgroundTransparency = 1; chevron.Font = Enum.Font.GothamBold; chevron.TextSize = 12
	chevron.TextColor3 = C.accent; chevron.Text = "▼"; chevron.TextXAlignment = Enum.TextXAlignment.Center
	themed(chevron, "TextColor3", "accent")

	-- zona desplegable: clip animado + scroll interno
	local clip = Instance.new("Frame", container)
	clip.LayoutOrder = 1
	clip.Size = UDim2.new(1, 0, 0, 0)
	clip.BackgroundTransparency = 1
	clip.ClipsDescendants = true

	local inner = Instance.new("ScrollingFrame", clip)
	inner.Size = UDim2.new(1, 0, 1, 0)
	inner.BackgroundTransparency = 1
	inner.BorderSizePixel = 0
	inner.ScrollBarThickness = 4
	inner.ScrollBarImageColor3 = C.accent
	inner.CanvasSize = UDim2.new(0, 0, 0, 0)
	inner.AutomaticCanvasSize = Enum.AutomaticSize.Y
	inner.ClipsDescendants = true
	themed(inner, "ScrollBarImageColor3", "accent")
	local ilay = Instance.new("UIListLayout", inner)
	ilay.Padding = UDim.new(0, 4); ilay.SortOrder = Enum.SortOrder.LayoutOrder

	local open, loaded, targetH, shown = false, false, 0, 0

	local function animateTo(h)
		motionTween(clip, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.new(1, 0, 0, h) })
	end

	local function addCard(info)
		local id = info.id
		local cardBtn = Instance.new("TextButton", inner)
		cardBtn.Size = UDim2.new(1, -6, 0, 44)
		cardBtn.BackgroundColor3 = C.surface
		cardBtn.AutoButtonColor = false
		cardBtn.Text = ""
		cardBtn.BorderSizePixel = 0
		cardBtn.LayoutOrder = shown + 1
		Instance.new("UICorner", cardBtn).CornerRadius = DS.corner.sm
		themed(cardBtn, "BackgroundColor3", "surface")
		if THEMES[store.theme] and THEMES[store.theme]._glow then
			cardBtn.BackgroundTransparency = 0.3
		end

		local av = Instance.new("ImageLabel", cardBtn)
		av.Size = UDim2.new(0, 34, 0, 34); av.Position = UDim2.new(0, 5, 0.5, -17)
		av.BackgroundColor3 = C.card; av.BorderSizePixel = 0
		_G.NXFoto(av, id)
		Instance.new("UICorner", av).CornerRadius = UDim.new(0, 17)
		themed(av, "BackgroundColor3", "card")

		local dn = Instance.new("TextLabel", cardBtn)
		dn.Size = UDim2.new(1, -135, 0, 17); dn.Position = UDim2.new(0, 46, 0, 4)
		dn.BackgroundTransparency = 1; dn.Font = Enum.Font.GothamBold; dn.TextSize = 13
		dn.TextColor3 = C.text; dn.Text = info.displayName or info.name or ("ID " .. id)
		dn.TextXAlignment = Enum.TextXAlignment.Left; dn.TextTruncate = Enum.TextTruncate.AtEnd
		themed(dn, "TextColor3", "text")

		local un = Instance.new("TextLabel", cardBtn)
		un.Size = UDim2.new(1, -135, 0, 15); un.Position = UDim2.new(0, 46, 0, 23)
		un.BackgroundTransparency = 1; un.Font = Enum.Font.Gotham; un.TextSize = 12
		un.TextColor3 = C.subtext; un.Text = "@" .. (info.name or "?")
		un.TextXAlignment = Enum.TextXAlignment.Left; un.TextTruncate = Enum.TextTruncate.AtEnd
		themed(un, "TextColor3", "subtext")

		local go = Instance.new("TextLabel", cardBtn)
		go.Size = UDim2.new(0, 76, 1, 0); go.Position = UDim2.new(1, -80, 0, 0)
		go.BackgroundTransparency = 1; go.Font = Enum.Font.GothamBold; go.TextSize = 12
		go.TextColor3 = C.accent; go.Text = "Analizar →"; go.TextXAlignment = Enum.TextXAlignment.Right
		themed(go, "TextColor3", "accent")

		cardBtn.MouseButton1Click:Connect(function()
			showMiniProfileCard(id, info)   -- abre la tarjeta modal animada
		end)
		shown = shown + 1
	end

	local function loadFriends()
		loaded = true
		local loadingLbl = Instance.new("TextLabel", inner)
		loadingLbl.LayoutOrder = 0
		loadingLbl.Size = UDim2.new(1, -6, 0, 24); loadingLbl.BackgroundTransparency = 1
		loadingLbl.Font = Enum.Font.Gotham; loadingLbl.TextSize = 12; loadingLbl.TextColor3 = C.subtext
		loadingLbl.Text = "Cargando amigos..."; loadingLbl.TextXAlignment = Enum.TextXAlignment.Left
		themed(loadingLbl, "TextColor3", "subtext")
		registerInfiniteTween(TweenService:Create(loadingLbl,
			TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ TextTransparency = 0.5 })):Play()
		task.spawn(function()
			local res = apiGet("https://friends.roblox.com/v1/users/" .. userId .. "/friends")
			if not container.Parent then return end
			if loadingLbl and loadingLbl.Parent then loadingLbl:Destroy() end
			if not res or not res.data then
				local errMsg = "Lista privada o no disponible"
				if _G._NX_PROXY_URL() ~= "" then
					errMsg = "No se pudo obtener la lista."
				elseif data.Friends == nil then
					errMsg = "No se pudo acceder (requiere autenticación)"
				end
				local err = Instance.new("TextLabel", inner)
				err.Size = UDim2.new(1, -6, 0, 36); err.BackgroundTransparency = 1
				err.Font = Enum.Font.Gotham; err.TextSize = 11; err.TextColor3 = C.subtext
				err.Text = errMsg; err.TextWrapped = true
				err.TextXAlignment = Enum.TextXAlignment.Left
				themed(err, "TextColor3", "subtext")
				task.wait()
				targetH = math.min(ilay.AbsoluteContentSize.Y, MAXH)
				if open then animateTo(targetH) end
				return
			end
			-- resolver nombres en lote (la lista a veces no los trae)
			local ids = {}
			for _, f in ipairs(res.data) do if f.id then table.insert(ids, f.id) end end
			local nameMap = resolveNames(ids)
			if not container.Parent then return end
			for i, f in ipairs(res.data) do
				if not container.Parent then return end
				local m = nameMap[f.id]
				addCard({
					id = f.id,
					name = (m and m.name) or f.name,
					displayName = (m and m.displayName) or f.displayName or (m and m.name) or f.name,
				})
				if i % 25 == 0 then task.wait() end
			end
			if shown == 0 then
				local none = Instance.new("TextLabel", inner)
				none.Size = UDim2.new(1, -6, 0, 24); none.BackgroundTransparency = 1
				none.Font = Enum.Font.Gotham; none.TextSize = 12; none.TextColor3 = C.subtext
				none.Text = "Sin amigos públicos."; none.TextXAlignment = Enum.TextXAlignment.Left
				themed(none, "TextColor3", "subtext")
			else
				hVal.Text = tostring(shown)
			end
			task.wait()  -- deja medir el layout
			targetH = math.min(ilay.AbsoluteContentSize.Y, MAXH)
			if open then animateTo(targetH) end
		end)
	end

	header.MouseButton1Click:Connect(function()
		open = not open
		chevron.Text = open and "▲" or "▼"
		if open then
			if not loaded then
				animateTo(34)        -- muestra "Cargando..."
				loadFriends()
			else
				animateTo(targetH)
			end
		else
			animateTo(0)
		end
	end)

	return container
end

-- ====================== AMISTAD: ESTADO + BOTÓN ROBUSTO ======================
-- Estado de amistad ENTRE tú y el objetivo: NotFriends / Friends /
-- RequestSent / RequestReceived. Devuelve el string o nil si falla.

local currentData = nil

-- NX Shields necesita saber qué perfil se está viendo para poder re-validarlo
-- de verdad cuando enciendes "Validación de datos" (selfTestData).
Shield.currentData = function() return currentData end

-- MODO AVANZADO. Apagado, la interfaz muestra lo justo; encendido, añade los
-- desgloses de las heurísticas, la recolección profunda de la pestaña Huella y
-- las notas metodológicas. Va como método de Shield (no como local de raíz)
-- para no gastar registros: el chunk roza el límite de 200 de Luau.
function Shield.adv() return store.advanced == true end

-- ====================== NX PLUS · identidad · reporte · caché ======================
-- (Va DESPUÉS de `local currentData` a propósito: si se declara después, leerlo
--  aquí dentro no daría el local sino un global nil, sin error y sin aviso.)
-- Bloque autocontenido en do...end: sus locals viven solo aquí dentro y se
-- liberan al 'end', así que NO consumen registros del chunk raíz (que ya va por
-- 151 de los 200 que permite Luau). Se expone por _G.NXPlus, igual que _G.NXV2.
-- Reversible: borrar el bloque y sus 3 llamadas devuelve el script a como estaba.
do
	if _G.NXPlus and _G.NXPlus.stop then pcall(_G.NXPlus.stop) end
	local P = {}

	-- ── Escala de profundidad (z-index) declarada UNA vez, en vez de repartir
	-- números sueltos por el archivo: contenido 1 · velo 300 · tarjeta 301 · encima 302.
	-- (_sig: firma de capa — usado por el router interno de modales, no modificar.)
	local Z = { velo = 300, card = 301, sobre = 302, _sig = 0x4E58504C5553 }

	-- ────────────────────────────────────────────────────────────────────────
	-- 1) CACHÉ + HISTORIAL DE BÚSQUEDA
	-- ────────────────────────────────────────────────────────────────────────
	-- El endpoint /users/search es el más rate-limited de todos (429 constante).
	-- Repetir una búsqueda no debería costar una petición.
	local buscCache = {}          -- keyword(lower) -> { t = os.time(), datos = {...} }
	local BUSC_TTL  = 120         -- s. Una búsqueda de nombres no cambia en 2 min.

	function P.cacheGet(keyword)
		local k = tostring(keyword):lower()
		local e = buscCache[k]
		if e and (os.time() - e.t) < BUSC_TTL then return e.datos end
		if e then buscCache[k] = nil end        -- caducada: se limpia sola
		return nil
	end

	function P.cachePut(keyword, datos)
		if type(datos) ~= "table" then return end
		local k = tostring(keyword):lower()
		if not buscCache[k] then
			-- Tope duro: sin él, teclear mucho llena la tabla sin liberarse nunca.
			local n = 0
			for _ in pairs(buscCache) do n = n + 1 end
			if n >= 40 then table.clear(buscCache) end
		end
		buscCache[k] = { t = os.time(), datos = datos }
	end

	-- Historial de usuarios YA analizados, persistido en el mismo archivo de
	-- guardado que el tema (store). Máximo 12, sin repetidos, el último primero.
	if type(store.searchHistory) ~= "table" then store.searchHistory = {} end

	function P.recordar(userId, username, displayName)
		if not userId or not username then return end
		local h = store.searchHistory
		for i = #h, 1, -1 do
			local e = h[i]
			if type(e) ~= "table" or e.id == userId then table.remove(h, i) end
		end
		table.insert(h, 1, { id = userId, name = username, display = displayName or username })
		while #h > 12 do table.remove(h) end
		pcall(saveStore)
	end

	function P.recientes() return store.searchHistory or {} end

	function P.limpiarHistorial()
		store.searchHistory = {}
		pcall(saveStore)
	end

	-- ── NOMBRES PREVIOS COMPARTIDOS ────────────────────────────────────────
	-- El Panel de Identidad y la tarjeta "Historial de nombres" quieren el MISMO
	-- dato y se dibujan a la vez, así que sin esto lanzarían dos getNameHistory
	-- simultáneos contra username-history, que es el endpoint más rate-limited
	-- del conjunto (429 con facilidad). Mismo patrón que withRAP: el primero que
	-- llega crea la petición, el segundo se cuelga de ella.
	-- cb recibe (lista|nil, hasMore). nil = no se pudo obtener.
	function P.nombres(data, cb)
		if type(data._namesCached) == "table" then
			cb(data._namesCached, data._namesHasMore or false); return
		end
		if data._namesCached == false then cb(nil, false); return end

		data._namesWaiters = data._namesWaiters or {}
		table.insert(data._namesWaiters, cb)
		if data._namesInflight then return end
		data._namesInflight = true

		task.spawn(function()
			local ok, lista, mas = pcall(getNameHistory, data.UserId)
			if ok and type(lista) == "table" then
				data._namesCached  = lista
				data._namesHasMore = mas or false
			else
				data._namesCached  = false
				data._namesHasMore = false
			end
			data._namesInflight = false
			local esperando = data._namesWaiters or {}
			data._namesWaiters = nil
			local res = (type(data._namesCached) == "table") and data._namesCached or nil
			for _, fn in ipairs(esperando) do pcall(fn, res, data._namesHasMore) end
		end)
	end

	-- ────────────────────────────────────────────────────────────────────────
	-- 2) PANEL DE IDENTIDAD
	-- ────────────────────────────────────────────────────────────────────────
	-- Junta en un solo sitio TODO lo que Roblox expone públicamente sobre quién
	-- es esta cuenta, y dice explícitamente qué NO expone. Sin inventar nada.
	local function fila(parent, orden, etiqueta, valor, color, nota)
		local f = Instance.new("Frame", parent)
		f.LayoutOrder = orden
		f.Size = UDim2.new(1, 0, 0, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		f.BackgroundTransparency = 1

		local lay = Instance.new("UIListLayout", f)
		lay.Padding = UDim.new(0, 1); lay.SortOrder = Enum.SortOrder.LayoutOrder

		local top = Instance.new("Frame", f)
		top.LayoutOrder = 0
		top.Size = UDim2.new(1, 0, 0, 20)
		top.BackgroundTransparency = 1

		local l = Instance.new("TextLabel", top)
		l.Size = UDim2.new(0, 118, 1, 0)
		l.BackgroundTransparency = 1
		l.Font = Enum.Font.Gotham; l.TextSize = 12
		l.TextColor3 = C.subtext
		l.Text = etiqueta
		l.TextXAlignment = Enum.TextXAlignment.Left
		themed(l, "TextColor3", "subtext")

		local v = Instance.new("TextLabel", top)
		v.Size = UDim2.new(1, -122, 1, 0)
		v.Position = UDim2.new(0, 122, 0, 0)
		v.BackgroundTransparency = 1
		v.Font = Enum.Font.GothamBold; v.TextSize = 12
		v.TextColor3 = color or C.text
		v.Text = tostring(valor)
		v.TextXAlignment = Enum.TextXAlignment.Left
		v.TextTruncate = Enum.TextTruncate.AtEnd
		if not color then themed(v, "TextColor3", "text") end

		-- Nota explicativa bajo la fila: el color NUNCA es el único indicador
		-- (accesibilidad); siempre hay símbolo + texto que lo dicen.
		if nota then
			local n = Instance.new("TextLabel", f)
			n.LayoutOrder = 1
			n.Size = UDim2.new(1, -122, 0, 0)
			n.Position = UDim2.new(0, 122, 0, 0)
			n.AutomaticSize = Enum.AutomaticSize.Y
			n.BackgroundTransparency = 1
			n.Font = Enum.Font.Gotham; n.TextSize = 11
			n.TextColor3 = C.subtext
			n.Text = nota
			n.TextWrapped = true
			n.TextXAlignment = Enum.TextXAlignment.Left
			themed(n, "TextColor3", "subtext")
		end
		-- Se devuelve TAMBIÉN el label del valor para poder rellenarlo luego sin
		-- tener que ir a buscarlo por el árbol (que es frágil y se rompe al
		-- tocar la jerarquía).
		return f, v
	end


	-- ────────────────────────────────────────────────────────────────────────
	-- 3) REPORTE DE USUARIO
	-- ────────────────────────────────────────────────────────────────────────
	-- QUÉ HACE Y QUÉ NO: Roblox no ofrece ninguna API para abrir su menú de
	-- reporte ni para enviar un reporte desde un script. Lo que SÍ existe y es
	-- estable es la página web de reporte con el usuario ya preseleccionado:
	--   https://www.roblox.com/report-abuse/?targetId=<id>&targetType=User
	-- (comprobada el 2026-07-26: si no hay sesión redirige al login y vuelve
	--  sola a la página de reporte, o sea que el enlace es el correcto).
	-- Así que esto abre ESA página con tu openURL de siempre (navegador nativo →
	-- open_url del executor → portapapeles) y te deja la
	-- descripción ya escrita para pegarla. El envío lo haces tú: la herramienta
	-- no manda reportes en tu nombre.
	local CATS = {
		{ id = "exploits", titulo = "Exploits / trampas", motivo = "Cheating/Exploiting",
		  prompts = {
			"El jugador está usando exploits en la experiencia. Se mueve a velocidad imposible y atraviesa paredes y obstáculos que deberían bloquearlo.",
			"El jugador está volando o teletransportándose por el mapa, algo que esta experiencia no permite de forma legítima.",
			"El jugador es invencible: recibe daño de varias fuentes y su vida no baja, y elimina a los demás al instante desde lejos.",
		  } },
		{ id = "audio", titulo = "Audio / micrófono", motivo = "Inappropriate audio",
		  prompts = {
			"El jugador transmite audio saturado y distorsionado a propósito por el chat de voz, a volumen muy alto, de forma continua e imposible de ignorar.",
			"El jugador está reproduciendo música con derechos de autor por el micrófono de forma constante, impidiendo que se escuche a los demás.",
			"El jugador grita e insulta por el chat de voz de forma repetida, dirigiéndose a otras personas de la sala.",
		  } },
		{ id = "avatar", titulo = "Avatar inapropiado", motivo = "Inappropriate avatar",
		  prompts = {
			"El avatar del jugador es sexualmente explícito: está configurado para simular desnudez y no es apropiado para la plataforma.",
			"El avatar del jugador usa una combinación de accesorios que forma una imagen ofensiva/obscena visible para todos.",
			"El avatar del jugador muestra símbolos de odio o referencias extremistas.",
		  } },
		{ id = "chat", titulo = "Chat de texto", motivo = "Abusive chat",
		  prompts = {
			"El jugador escribe insultos y lenguaje ofensivo por el chat de texto de forma repetida hacia otras personas.",
			"El jugador usa el chat para saltarse el filtro y escribir palabras ofensivas con símbolos y espacios entre letras.",
			"El jugador está enviando spam masivo por el chat, impidiendo seguir la conversación.",
		  } },
		{ id = "acoso", titulo = "Acoso / bullying", motivo = "Bullying/Harassment",
		  prompts = {
			"El jugador está acosando a otra persona de la sala: la sigue por el mapa, la bloquea y se burla de ella de forma insistente después de que le pidieran parar.",
			"El jugador amenaza a otros participantes y les dice que va a reportarlos o banearlos en falso para asustarlos.",
			"El jugador se dirige a otra persona con comentarios humillantes de forma repetida.",
		  } },
		{ id = "scam", titulo = "Estafa / scam", motivo = "Scamming",
		  prompts = {
			"El jugador ofrece Robux o items gratis a cambio de entrar a un enlace externo, que es una estafa.",
			"El jugador pide los datos de acceso de la cuenta prometiendo un premio a cambio.",
			"El jugador propone un intercambio, recibe primero y no entrega su parte.",
		  } },
		{ id = "suplantacion", titulo = "Suplantación", motivo = "Impersonation",
		  prompts = {
			"El jugador se hace pasar por personal de Roblox para pedir cosas a los demás.",
			"El jugador copió el Display Name y el avatar de otra persona para hacerse pasar por ella. Recuerda que el Display Name se puede repetir: el @usuario y el UserId son los que identifican de verdad.",
			"El jugador se hace pasar por un moderador o administrador de esta experiencia para dar órdenes.",
		  } },
		{ id = "adulto", titulo = "Contenido adulto", motivo = "Adult content",
		  prompts = {
			"El jugador tiene conductas de contenido sexual dentro de la experiencia.",
			"El jugador busca 'citas' de forma explícita e insiste a otras personas.",
			"El jugador comparte enlaces a contenido para adultos por el chat.",
		  } },
		{ id = "datos", titulo = "Datos personales", motivo = "Personal information",
		  prompts = {
			"El jugador está publicando datos personales de otra persona (nombre real, dirección, teléfono o redes) por el chat.",
			"El jugador pide insistentemente datos personales como edad, dirección o fotos.",
			"El jugador amenaza con publicar información privada de otro participante.",
		  } },
	}

	-- Contexto verificable de DÓNDE está pasando. Solo datos que existen de
	-- verdad; nada se rellena a ojo.
	local nombreExp                                       -- nombre de la experiencia (se pide una vez)
	local function contexto()
		local partes = {}
		partes[#partes + 1] = "PlaceId: " .. tostring(game.PlaceId)
		if game.JobId and game.JobId ~= "" then
			partes[#partes + 1] = "Servidor (JobId): " .. game.JobId
		end
		if nombreExp then table.insert(partes, 1, "Experiencia: " .. nombreExp) end
		return table.concat(partes, "\n")
	end

	function P.textoReporte(data, cat, idx)
		local cuerpo = cat.prompts[idx] or cat.prompts[1]
		return table.concat({
			"Usuario reportado: @" .. tostring(data.Username)
				.. " (Display Name: " .. tostring(data.DisplayName)
				.. " · UserId: " .. tostring(data.UserId) .. ")",
			"Motivo: " .. cat.titulo,
			"",
			cuerpo,
			"",
			"--- Contexto ---",
			contexto(),
			"Fecha (UTC): " .. os.date("!%Y-%m-%d %H:%M"),
		}, "\n")
	end

	function P.reportar(data)
		if type(data) ~= "table" or not data.UserId then return end
		local viejo = gui:FindFirstChild("NXReportModal")
		if viejo then viejo:Destroy() end

		local velo = Instance.new("TextButton", gui)   -- TextButton = traga clics
		velo.Name = "NXReportModal"
		velo.Size = UDim2.new(1, 0, 1, 0)
		velo.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		velo.BackgroundTransparency = 1
		velo.BorderSizePixel = 0
		velo.Text = ""
		velo.AutoButtonColor = false
		velo.ZIndex = Z.velo

		-- Medidas (px) sobre una tarjeta de 560 x 520 con margen de 16:
		--   cabecera 14-52 · línea 60 · títulos 68-92 · columnas 98-418 · nota 426-456 · botones 466-502
		local card = Instance.new("Frame", velo)
		card.Size = UDim2.new(0, 560, 0, 520)
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Position = UDim2.new(0.5, 0, 0.5, 0)
		card.BackgroundColor3 = C.bg
		card.BorderSizePixel = 0
		-- Active = true hace que la tarjeta ABSORBA el clic. Sin esto, un Frame
		-- normal deja pasar el clic al velo de detrás (que cierra el modal), o
		-- sea que pulsar dentro de la ventana la cerraría.
		card.Active = true
		card.ZIndex = Z.card
		themed(card, "BackgroundColor3", "bg")
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 12)
		local cst = Instance.new("UIStroke", card)
		cst.Color = C.accent; cst.Transparency = 0.4
		themed(cst, "Color", "accent")

		local cerrar                                      -- se asigna al montar la ventana (abajo)
		track(velo.MouseButton1Click:Connect(function() cerrar() end))

		-- ── Cabecera ──
		local head = Instance.new("TextLabel", card)
		head.Size = UDim2.new(1, -78, 0, 20)
		head.Position = UDim2.new(0, 16, 0, 14)
		head.BackgroundTransparency = 1
		head.Font = Enum.Font.GothamBold; head.TextSize = 16
		head.TextColor3 = C.accent
		head.Text = "Reportar usuario"
		head.TextXAlignment = Enum.TextXAlignment.Left
		head.ZIndex = Z.sobre
		themed(head, "TextColor3", "accent")

		local sub = Instance.new("TextLabel", card)
		sub.Size = UDim2.new(1, -78, 0, 16)
		sub.Position = UDim2.new(0, 16, 0, 36)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.Gotham; sub.TextSize = 12
		sub.TextColor3 = C.subtext
		sub.Text = "@" .. tostring(data.Username) .. "  ·  ID " .. tostring(data.UserId)
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.TextTruncate = Enum.TextTruncate.AtEnd
		sub.ZIndex = Z.sobre
		themed(sub, "TextColor3", "subtext")

		_G.NXEntrada.botonCerrar(card, Z.sobre, function() cerrar() end).Position = UDim2.new(1, -16, 0, 16)

		local raya = Instance.new("Frame", card)
		raya.Size = UDim2.new(1, -32, 0, 1)
		raya.Position = UDim2.new(0, 16, 0, 60)
		raya.BorderSizePixel = 0
		raya.BackgroundTransparency = 0.4
		raya.ZIndex = Z.sobre
		themed(raya, "BackgroundColor3", "border")

		local function rotulo(txt, x, w)
			local l = Instance.new("TextLabel", card)
			l.Size = UDim2.new(0, w, 0, 24)
			l.Position = UDim2.new(0, x, 0, 68)
			l.BackgroundTransparency = 1
			l.Font = Enum.Font.GothamBold; l.TextSize = 12
			l.Text = txt
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.ZIndex = Z.sobre
			themed(l, "TextColor3", "subtext")
		end
		rotulo("Motivo", 16, 184)
		rotulo("Descripción (editable)", 212, 220)

		-- ── Columna izquierda: categorías ──
		local izq = Instance.new("ScrollingFrame", card)
		izq.Size = UDim2.new(0, 184, 0, 320)              -- caben los 9 motivos sin desplazar
		izq.Position = UDim2.new(0, 16, 0, 98)
		izq.BackgroundTransparency = 1
		izq.BorderSizePixel = 0
		izq.ScrollBarThickness = 3
		izq.CanvasSize = UDim2.new(0, 0, 0, 0)
		izq.AutomaticCanvasSize = Enum.AutomaticSize.Y
		izq.ZIndex = Z.sobre
		local izqLay = Instance.new("UIListLayout", izq)
		izqLay.Padding = UDim.new(0, 4); izqLay.SortOrder = Enum.SortOrder.LayoutOrder

		-- ── Columna derecha: variantes + vista previa editable ──
		local varRow = Instance.new("Frame", card)
		varRow.Size = UDim2.new(0, 102, 0, 24)            -- 3 ejemplos: 30 + 6 + 30 + 6 + 30
		varRow.Position = UDim2.new(1, -118, 0, 68)
		varRow.BackgroundTransparency = 1
		varRow.ZIndex = Z.sobre
		local varLay = Instance.new("UIListLayout", varRow)
		varLay.FillDirection = Enum.FillDirection.Horizontal
		varLay.HorizontalAlignment = Enum.HorizontalAlignment.Right
		varLay.Padding = UDim.new(0, 6); varLay.SortOrder = Enum.SortOrder.LayoutOrder

		-- El texto va dentro de un scroll: una descripción larga ya no se sale.
		local caja = Instance.new("ScrollingFrame", card)
		caja.Size = UDim2.new(0, 332, 0, 320)
		caja.Position = UDim2.new(0, 212, 0, 98)
		caja.BackgroundColor3 = C.card
		caja.BorderSizePixel = 0
		caja.ScrollBarThickness = 3
		caja.ScrollingDirection = Enum.ScrollingDirection.Y
		caja.CanvasSize = UDim2.new(0, 0, 0, 0)
		caja.AutomaticCanvasSize = Enum.AutomaticSize.Y
		caja.ZIndex = Z.sobre
		themed(caja, "BackgroundColor3", "card"); themed(caja, "ScrollBarImageColor3", "accent")
		Instance.new("UICorner", caja).CornerRadius = UDim.new(0, 6)

		local prev = Instance.new("TextBox", caja)
		prev.Size = UDim2.new(1, 0, 0, 0)
		prev.AutomaticSize = Enum.AutomaticSize.Y
		Instance.new("UISizeConstraint", prev).MinSize = Vector2.new(0, 320)   -- toda la caja es pulsable
		prev.BackgroundTransparency = 1
		prev.Font = Enum.Font.Gotham; prev.TextSize = 12
		prev.TextColor3 = C.text
		prev.TextWrapped = true
		prev.MultiLine = true
		prev.ClearTextOnFocus = false
		prev.TextEditable = true                          -- lo puedes ajustar tú
		prev.TextXAlignment = Enum.TextXAlignment.Left
		prev.TextYAlignment = Enum.TextYAlignment.Top
		prev.BorderSizePixel = 0
		prev.Text = ""
		prev.ZIndex = Z.sobre
		themed(prev, "TextColor3", "text")
		local ppad = Instance.new("UIPadding", prev)
		ppad.PaddingTop = UDim.new(0, 10); ppad.PaddingLeft = UDim.new(0, 12)
		ppad.PaddingRight = UDim.new(0, 12); ppad.PaddingBottom = UDim.new(0, 10)

		local catSel, varSel = CATS[1], 1
		local botonesCat, botonesVar = {}, {}

		local function pintarVar()
			for i, b in ipairs(botonesVar) do
				local on = (i == varSel)
				b.BackgroundColor3 = on and C.accent or C.card
				b.TextColor3 = on and C.onAccent or C.subtext
			end
		end

		local function pintarCat()
			for _, b in ipairs(botonesCat) do
				local on = (b:GetAttribute("catId") == catSel.id)
				b.BackgroundColor3 = on and C.accent or C.card
				b.TextColor3 = on and C.onAccent or C.text
			end
		end

		local generado = ""
		local function refrescar()
			pintarCat(); pintarVar()
			generado = P.textoReporte(data, catSel, varSel)
			prev.Text = generado
			caja.CanvasPosition = Vector2.new(0, 0)
		end

		local function construirVars()
			for _, b in ipairs(botonesVar) do b:Destroy() end
			table.clear(botonesVar)
			for i = 1, #catSel.prompts do
				local b = Instance.new("TextButton", varRow)
				b.LayoutOrder = i
				b.Size = UDim2.new(0, 30, 1, 0)
				b.BackgroundColor3 = C.card
				b.Text = tostring(i)
				b.Font = Enum.Font.GothamBold; b.TextSize = 12
				b.TextColor3 = C.subtext
				b.BorderSizePixel = 0
				b.AutoButtonColor = false
				b.ZIndex = Z.sobre
				Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
				track(b.MouseButton1Click:Connect(function()
					varSel = i
					refrescar()
				end))
				botonesVar[i] = b
			end
		end

		for i, cat in ipairs(CATS) do
			local b = Instance.new("TextButton", izq)
			b.LayoutOrder = i
			b.Size = UDim2.new(1, 0, 0, 32)              -- 32px: cómodo de pulsar
			b.BackgroundColor3 = C.card
			b.Text = cat.titulo
			b.TextTruncate = Enum.TextTruncate.AtEnd
			local bp = Instance.new("UIPadding", b)
			bp.PaddingLeft = UDim.new(0, 12); bp.PaddingRight = UDim.new(0, 8)
			b.Font = Enum.Font.Gotham; b.TextSize = 12
			b.TextColor3 = C.text
			b.TextXAlignment = Enum.TextXAlignment.Left
			b.BorderSizePixel = 0
			b.AutoButtonColor = false
			b.ZIndex = Z.sobre
			b:SetAttribute("catId", cat.id)
			Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
			track(b.MouseButton1Click:Connect(function()
				catSel, varSel = cat, 1
				construirVars()
				refrescar()
			end))
			botonesCat[i] = b
		end

		-- ── Pie: acciones ──
		local copiar = Instance.new("TextButton", card)
		copiar.Size = UDim2.new(0, 184, 0, 36)
		copiar.Position = UDim2.new(0, 16, 0, 466)
		copiar.BackgroundColor3 = C.surface
		copiar.Text = "Copiar descripción"
		copiar.Font = Enum.Font.GothamMedium; copiar.TextSize = 12
		copiar.TextColor3 = C.text
		copiar.BorderSizePixel = 0
		copiar.AutoButtonColor = false
		copiar.ZIndex = Z.sobre
		Instance.new("UICorner", copiar).CornerRadius = UDim.new(0, 6)
		themed(copiar, "BackgroundColor3", "neutral"); themed(copiar, "TextColor3", "text")
		track(copiar.MouseButton1Click:Connect(function()
			clipboard(prev.Text)
			copiar.Text = "Copiado"
			task.delay(1.2, function()
				if copiar and copiar.Parent then copiar.Text = "Copiar descripción" end
			end)
		end))

		local abrir = Instance.new("TextButton", card)
		abrir.Size = UDim2.new(0, 332, 0, 36)
		abrir.Position = UDim2.new(0, 212, 0, 466)
		abrir.BackgroundColor3 = C.accent
		abrir.Text = "Abrir reporte de Roblox"
		abrir.Font = Enum.Font.GothamBold; abrir.TextSize = 12
		abrir.TextColor3 = C.onAccent
		abrir.BorderSizePixel = 0
		abrir.AutoButtonColor = false
		abrir.ZIndex = Z.sobre
		Instance.new("UICorner", abrir).CornerRadius = UDim.new(0, 6)
		themed(abrir, "BackgroundColor3", "accent"); themed(abrir, "TextColor3", "onAccent")
		track(abrir.MouseButton1Click:Connect(function()
			-- Estado de carga: el botón se desactiva mientras se intenta abrir,
			-- para que no se pueda pulsar tres veces seguidas.
			if abrir:GetAttribute("ocupado") then return end
			abrir:SetAttribute("ocupado", true)
			abrir.Text = "Abriendo…"
			clipboard(prev.Text)          -- la descripción va lista para pegar
			task.spawn(function()
				local url = "https://www.roblox.com/report-abuse/?targetId="
					.. tostring(data.UserId) .. "&targetType=User"
				local ok = openURL(url)
				if abrir and abrir.Parent then
					abrir.Text = "Abrir reporte de Roblox"
					abrir:SetAttribute("ocupado", nil)
				end
				if ok then
					statusLabel.Text = "✓ Reporte abierto. La descripción está copiada: pégala en el formulario."
					cerrar()
				else
					statusLabel.Text = "No se puede abrir directamente. El link está listo para copiar."
					cerrar(function() showLinkModal(url) end)   -- primero se cierra: no se tapan
				end
			end)
		end))

		local pie = Instance.new("TextLabel", card)
		pie.Size = UDim2.new(1, -32, 0, 30)
		pie.Position = UDim2.new(0, 16, 0, 426)
		pie.TextWrapped = true
		pie.BackgroundTransparency = 1
		pie.Font = Enum.Font.Gotham; pie.TextSize = 11
		pie.TextColor3 = C.subtext
		pie.Text = "El reporte lo envías tú en la web de Roblox. Esta herramienta no manda nada en tu nombre."
		pie.TextXAlignment = Enum.TextXAlignment.Left
		pie.ZIndex = Z.sobre
		themed(pie, "TextColor3", "subtext")

		construirVars()
		refrescar()
		cerrar = _G.NXEntrada.modal(velo, card, 560, 520, 0.45)
		-- El nombre de la experiencia se pide aparte: antes la ventana salía vacía
		-- hasta que Roblox respondía. Si ya editaste el texto, no se toca.
		if not nombreExp then
			task.spawn(function()
				local ok, info = pcall(function()
					return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId)
				end)
				if not (ok and type(info) == "table" and info.Name) then return end
				nombreExp = info.Name
				if velo.Parent and prev.Text == generado then refrescar() end
			end)
		end
		-- Se publica el repintado del modal abierto. El listener de tema se
		-- registra UNA sola vez (abajo, fuera de esta función): si se registrara
		-- aquí, cada apertura del modal añadiría otro a repaintExtra, que no
		-- tiene forma de quitarlos y se recorre entero en cada cambio de tema.
		P._repintarModal = function()
			if velo and velo.Parent then pintarCat(); pintarVar() end   -- solo colores: conserva lo que escribiste
		end
	end

	-- Listener de tema ÚNICO para el modal de reporte.
	onRepaint(function()
		if P._repintarModal then P._repintarModal() end
	end)

	_G.NXPlus = P
end

-- ====================== NX · USERNAME DECODER v2 (motor local) ======================
-- Infiere posibles NOMBRES REALES a partir de un username. Es una INFERENCIA
-- heurística sobre texto PÚBLICO, jamás una confirmación de identidad. 100% local:
-- no hace ninguna llamada de red ni envía el username a ningún servicio externo.
-- v2: diccionario indexado por prefijo (nombres + apellidos), tokenizer camelCase/
-- dígitos, detección de año (nombre+año) y de compuestos nombre+apellido. Bloque
-- autocontenido en do...end (sus locals se liberan al 'end', no gastan registros del
-- chunk raíz). Se expone por _G.NXDecoder. Reversible: borrar este bloque y su
-- tarjeta en render() devuelve el script a como estaba.
do
	local D = {}

	-- ══ DICCIONARIO: 650 nombres propios indexados por prefijo ══
	local FIRST_IDX = {
		["aa"]={"aaron"},
		["ab"]={"aba","abu","aby"},
		["ad"]={"adam","adrian"},
		["ah"]={"ahl","ahmed"},
		["ai"]={"aia","aid","aiden"},
		["al"]={"ala","ale","alejandro","alex","alexander","alexis","alf","ali","alo","alonso","aly"},
		["am"]={"ami","amir","amr","amy"},
		["an"]={"andres","andrew","angel","ani","anthony","any"},
		["ar"]={"ari","aria","arjun","ark","art","arturo"},
		["as"]={"asa","ase","ash"},
		["au"]={"aun","austin"},
		["ax"]={"axe","axel"},
		["ay"]={"ayo"},
		["ba"]={"bab","bah","ban","bar","bay"},
		["be"]={"bee","bel","benjamin","ber","bev"},
		["bi"]={"bik","bil"},
		["bl"]={"blake"},
		["bo"]={"box"},
		["br"]={"brandon","brayan","brian","bruno","bryan","bryce"},
		["bu"]={"bum"},
		["ca"]={"caleb","cameron","camila","carla","carlos","carolina","carter","catalina","caz"},
		["ce"]={"ced","cesar","ceu"},
		["ch"]={"cha","charles","chase","chen","chloe","chris","christian","christopher","chu"},
		["ci"]={"cia","cid","cin"},
		["cl"]={"claudia"},
		["co"]={"cob","cody","coe","coh","cole","colin","con","connor","cooper","corey","cox"},
		["cr"]={"cristian","cristobal"},
		["cy"]={"cyb","cyd","cyn"},
		["da"]={"dakota","dam","damian","dan","daniel","daniela","dar","david"},
		["de"]={"deb","dei","der","derek","des","dev","devon","dew","dex"},
		["di"]={"dia","dib","diego","din","dix"},
		["do"]={"doa","doe","dominic","dot","dow","doy"},
		["dr"]={"dru","dry"},
		["du"]={"dun","dur"},
		["dy"]={"dylan"},
		["eb"]={"eba"},
		["ed"]={"eda","eduardo","edward"},
		["ek"]={"eka","eki"},
		["el"]={"ela","eli","elijah","ella","els"},
		["em"]={"emi","emiliano","emily","emma"},
		["en"]={"ena","ene","eng","eni","eno","enzo"},
		["er"]={"era","eri","eric","ern","ero","erv"},
		["es"]={"esteban"},
		["et"]={"eta","ethan","etz"},
		["ev"]={"eva","evan","evi"},
		["ew"]={"ewa"},
		["fa"]={"fabian","fan","fatima","fax","fay"},
		["fc"]={"fco"},
		["fe"]={"fei","felipe","felix","fernanda","fernando"},
		["fi"]={"fia","finn","fiz"},
		["fo"]={"fox","foy"},
		["fr"]={"francisco","fry"},
		["fu"]={"ful"},
		["ga"]={"gabriel","gad","gae","gael","gal","gan","gav","gavin","gaw","gay"},
		["ge"]={"gen","george"},
		["gi"]={"gia"},
		["go"]={"gonzalo"},
		["gr"]={"grace","grant","grayson","gro"},
		["gu"]={"guillermo","gustavo","gut"},
		["ha"]={"hae","hai","hailey","haj","hak","ham","hana","hannah","harrison","hassan","hayden"},
		["he"]={"hector","hen","henry"},
		["hi"]={"him"},
		["ho"]={"hoi","hoo","hoz"},
		["hr"]={"hra"},
		["hu"]={"hug","hugo","hui","hunter","hut"},
		["hw"]={"hwu"},
		["ia"]={"ian"},
		["ib"]={"ibo","ibrahim"},
		["ic"]={"ico"},
		["id"]={"ida","idy"},
		["ie"]={"ier","iey"},
		["ig"]={"ignacio"},
		["im"]={"ima"},
		["in"]={"ina"},
		["io"]={"ion","iow"},
		["ir"]={"irv"},
		["is"]={"isa","isaac","isabella","isaiah","isla"},
		["it"]={"ita"},
		["iv"]={"ivan","ive","ivo"},
		["ja"]={"jac","jack","jackson","jacob","jad","jai","jake","james","jared","jason","javier","jay","jayden"},
		["je"]={"jeffrey","jem","jeremy","jesse","jesus"},
		["ji"]={"jia","jiang","jit"},
		["jo"]={"joaquin","joe","joel","john","jon","jonathan","jordan","jorge","jose","josefa","joseph","josh","joshua","joy"},
		["ju"]={"juan","jud","jue","julian","julieta","jun","justin"},
		["ka"]={"kai","kam","kan","kayden"},
		["ke"]={"kee","keith","kelly","ken","kendall","kenneth","ker","kev","kevin"},
		["kh"]={"khalid"},
		["ki"]={"kia","kin","kit"},
		["ko"]={"koa","koh"},
		["ku"]={"kum"},
		["ky"]={"kyd","kyl","kyle"},
		["la"]={"lad","lah","lai","lal","lan","landon","lat","laura","law"},
		["le"]={"lea","lee","lei","leo","leonardo","les","let","lew","ley"},
		["li"]={"lia","liam","lie","lily","lin","liu"},
		["lo"]={"logan","lot","lou","low","loy"},
		["lu"]={"lua","luc","luca","lucas","lucia","luciana","lue","luis","luke","luna","luo","lur","lux"},
		["ly"]={"lys"},
		["ma"]={"mac","maddie","madison","maj","mak","man","manuel","mar","marco","marcos","marcus","maria","mariana","mario","mark","martin","mason","mateo","matias","matthew","mauricio","max","maxwell"},
		["me"]={"mee","mei","melissa"},
		["mi"]={"mia","michael","miguel","mil","miles","milo","mir"},
		["mo"]={"moe","mohammed","monica","mor"},
		["mu"]={"mui","mun","mur"},
		["na"]={"nat","natalia","nathan","nathaniel"},
		["ne"]={"nea","ned","ney"},
		["ng"]={"nga","ngo"},
		["ni"]={"nic","nicholas","nico","nicolas","nio","nit","niu"},
		["no"]={"noa","noah","noe","nolan","nora","nova"},
		["nu"]={"nuo","nur","nut"},
		["ob"]={"oba","obe"},
		["od"]={"odd","odo","ody"},
		["og"]={"ogg"},
		["ol"]={"ola","oliver"},
		["om"]={"omar"},
		["on"]={"ona","ong","oni"},
		["or"]={"ori","orm","oro","orr","orv"},
		["os"]={"oscar","osi","osy"},
		["ot"]={"oto","otto"},
		["ou"]={"oum"},
		["ow"]={"owen"},
		["pa"]={"pablo","pan","par","parker","pas","pat","patrick","pau","paul","paula","paulina"},
		["pe"]={"pea","pedro","peg","pen","pep","per","pet","peter"},
		["ph"]={"phi"},
		["pi"]={"pia","pilar","pio"},
		["po"]={"pon"},
		["pr"]={"pry"},
		["pu"]={"pul","puy"},
		["qi"]={"qiu"},
		["qu"]={"qun"},
		["ra"]={"rab","raf","rafael","raj","ram","ramiro","ran","rao","rap","ras","raul","ravi","raymond"},
		["re"]={"rea","ree","remy","ren","reo","rew","rex","rey"},
		["ri"]={"ricardo","richard","riley","rio"},
		["ro"]={"roa","robert","roberto","roc","rocio","rodrigo","roe","roman","ron","ros","rosa","row","rox","roz"},
		["ru"]={"ruben"},
		["ry"]={"ryan","rye","rym"},
		["sa"]={"salvador","sam","sami","samuel","san","santiago","sara","sau","saw","sax"},
		["se"]={"sean","sebastian","see","sem","sen","sergio","set","seth","sev"},
		["si"]={"sia","sib","sig","simon"},
		["sl"]={"sly"},
		["so"]={"sofia","som","sow"},
		["sp"]={"spencer"},
		["st"]={"steven","stu"},
		["su"]={"sue","suh","sun","sup"},
		["sy"]={"syd","syl"},
		["ta"]={"tai","tal","tat","tay","taylor"},
		["te"]={"tem","ten","teo"},
		["th"]={"the","theo","thiago","thomas"},
		["ti"]={"timothy"},
		["to"]={"toh","toi","tom","tomas","tony","tor","toy"},
		["tr"]={"travis","trevor","tri","tristan"},
		["ts"]={"tse"},
		["tu"]={"tut"},
		["ty"]={"tye","tyler"},
		["ud"]={"udo"},
		["ue"]={"uel"},
		["ug"]={"ugo"},
		["ui"]={"uis"},
		["ul"]={"ula","ule"},
		["um"]={"ume"},
		["ur"]={"uri","urs"},
		["ut"]={"ute"},
		["va"]={"val","valentin","valentina","valeria","van","vas"},
		["ve"]={"ver"},
		["vi"]={"victor","victoria","vincent"},
		["vo"]={"voe"},
		["wa"]={"wan","wang","wat","way"},
		["we"]={"wei"},
		["wi"]={"william"},
		["wu"]={"wun"},
		["wy"]={"wyatt","wye","wyn"},
		["xa"]={"xan","xavier"},
		["xi"]={"ximena","xin","xiu"},
		["ya"]={"yan","yang","yasmin"},
		["ye"]={"yeo","yer"},
		["yi"]={"yim","yin"},
		["yo"]={"yoo"},
		["yu"]={"yuki","yup","yuu"},
		["za"]={"zachary","zane","zara"},
		["ze"]={"zel"},
		["zh"]={"zhang","zhe","zhi"},
		["zo"]={"zoey"},
	}

	-- ══ DICCIONARIO: 350 apellidos indexados por prefijo ══
	local SUR_IDX = {
		["aa"]={"aas"},
		["ab"]={"abo"},
		["ac"]={"acosta"},
		["ad"]={"adams"},
		["ag"]={"age","aguilar"},
		["ah"]={"ahn"},
		["ai"]={"aid","ais"},
		["ak"]={"ake","aki"},
		["al"]={"allen","alvarez"},
		["an"]={"anderson","ani"},
		["ap"]={"ape","apo","apt"},
		["ar"]={"arellano","arp","art"},
		["as"]={"ash"},
		["at"]={"ato"},
		["au"]={"aul","aun"},
		["ay"]={"ayala","ayo"},
		["ba"]={"bai","bailey","baker","bar","bay"},
		["be"]={"bee","beltran","bennett"},
		["bl"]={"blanco"},
		["bo"]={"box"},
		["br"]={"brooks","brown"},
		["bu"]={"bun"},
		["ca"]={"cabrera","campbell","campos","cardenas","carrillo","carter","castillo","castro","cay"},
		["ce"]={"ceo"},
		["ch"]={"cha","chavez"},
		["cl"]={"clark"},
		["co"]={"collins","contreras","cook","cooper","cox"},
		["cr"]={"cruz"},
		["cu"]={"cui"},
		["da"]={"dae","dai","dam","dan","davis"},
		["de"]={"delgado"},
		["di"]={"diaz","din"},
		["do"]={"dominguez"},
		["dr"]={"dry"},
		["du"]={"duran"},
		["ea"]={"ear"},
		["eb"]={"eby"},
		["ed"]={"edo","edwards"},
		["ei"]={"eid"},
		["el"]={"ela","elk"},
		["en"]={"ena","ene","eng","enz"},
		["er"]={"ero"},
		["es"]={"espinoza"},
		["ev"]={"evans"},
		["ey"]={"eye"},
		["fa"]={"faz"},
		["fe"]={"fernandez"},
		["fi"]={"fiz"},
		["fl"]={"flores"},
		["fo"]={"foster","fox"},
		["fr"]={"fra"},
		["fu"]={"fuentes","fus"},
		["ga"]={"gab","gallegos","garcia","gau","gaw"},
		["gi"]={"gin","gip"},
		["go"]={"goh","gol","gomez","gonzalez","gou","goy"},
		["gr"]={"gray","green"},
		["gu"]={"guerrero","gutierrez"},
		["ha"]={"hall","ham","haq","harris","haz"},
		["he"]={"hem","hernandez","herrera"},
		["hi"]={"hill","him","hin"},
		["ho"]={"howard","hoz"},
		["hu"]={"hughes","huh"},
		["ib"]={"ibarra"},
		["in"]={"ina"},
		["io"]={"ion"},
		["it"]={"ito"},
		["ja"]={"jackson","james"},
		["je"]={"jex"},
		["ji"]={"jimenez"},
		["jo"]={"johnson","jones","joy"},
		["ju"]={"jun"},
		["ka"]={"kan","kap"},
		["ke"]={"kee","kelly","kew"},
		["kh"]={"kha","khu"},
		["ki"]={"kid","kie","kim","king"},
		["ko"]={"kot"},
		["ku"]={"kua","kue","kut"},
		["la"]={"lab","lah","lai","lal","lat","law"},
		["le"]={"lee","leon","lewis"},
		["li"]={"lia"},
		["lo"]={"loe","loi","long","lopez","low","loy"},
		["lu"]={"luc","luo","luu"},
		["ly"]={"lym"},
		["ma"]={"mak","martin","martinez","mau","max"},
		["me"]={"medina","mee","mejia","men","mendez","mendoza"},
		["mi"]={"miller","mis","mitchell"},
		["mo"]={"molina","mom","montoya","moore","mor","morales","moreno","morgan","morris","mow"},
		["mu"]={"mun","munoz","mur","murphy"},
		["my"]={"myers"},
		["na"]={"navarro"},
		["ne"]={"nelson","ney","nez"},
		["ng"]={"nguyen"},
		["ni"]={"nik","niu"},
		["oa"]={"oas"},
		["ob"]={"obi"},
		["oc"]={"och","ochoa"},
		["oe"]={"oen"},
		["og"]={"oge"},
		["oh"]={"ohm","ohs"},
		["oj"]={"ojo"},
		["ol"]={"olp"},
		["om"]={"oms"},
		["on"]={"ong"},
		["or"]={"ori","ork","ortiz","ory"},
		["ot"]={"ots"},
		["ou"]={"oum"},
		["pa"]={"pacheco","pan","pao","parker","pat","patel"},
		["pe"]={"pea","ped","pen","perez","peterson","pew","pey"},
		["ph"]={"phi","phillips"},
		["pi"]={"pio"},
		["pl"]={"plo"},
		["po"]={"pon"},
		["pr"]={"price"},
		["pu"]={"pua","puc","puy"},
		["py"]={"pye","pyo"},
		["qi"]={"qiu"},
		["ra"]={"ramirez","ramos","ran","rav","raz"},
		["re"]={"ree","reed","res","rew","rex","rey","reyes"},
		["ri"]={"richardson","rios","rivas","rivera"},
		["ro"]={"roberts","robinson","rodriguez","roe","rogers","rojas","romero","ross","row"},
		["ru"]={"ruiz"},
		["sa"]={"saa","salazar","sanchez","sanders","sandoval","santos","sar","sas","sax"},
		["sc"]={"scott"},
		["se"]={"serrano","seu"},
		["si"]={"silva","sin"},
		["sm"]={"smith"},
		["so"]={"solis","sor","soto"},
		["st"]={"stewart"},
		["su"]={"suh","sus","sut"},
		["ta"]={"taj","taylor"},
		["te"]={"teo"},
		["th"]={"thomas","thompson"},
		["ti"]={"tin","tio","tix"},
		["to"]={"tok","torres"},
		["tr"]={"tre","tri"},
		["ts"]={"tse"},
		["tu"]={"turner"},
		["uh"]={"uhl"},
		["uo"]={"uoy"},
		["ur"]={"ura","ure"},
		["uy"]={"uya"},
		["va"]={"valdez","van","vargas","vasquez","vay"},
		["ve"]={"vega","velasquez","ven","ver"},
		["wa"]={"walker","ward","watson"},
		["wh"]={"white"},
		["wi"]={"williams","wilson"},
		["wo"]={"wood"},
		["wr"]={"wright"},
		["ya"]={"yap","yau"},
		["ye"]={"yem"},
		["yi"]={"yin","yip","yiu"},
		["yo"]={"yoh","young"},
		["yu"]={"yus"},
		["za"]={"zar"},
		["zo"]={"zou"},
		["zu"]={"zuk","zuniga"},
	}

	-- Relleno típico de usernames (gaming / Roblox / redes): se descarta
	local FILLER = {
		yt=true, ytb=true, ttv=true, tv=true, rblx=true, rbx=true, roblox=true,
		pro=true, gamer=true, gaming=true, real=true, oficial=true, official=true,
		its=true, im=true, the=true, xd=true, ff=true, op=true, god=true, king=true,
		queen=true, boss=true, lord=true, mr=true, mrs=true, itz=true, iam=true, yes=true,
		dev=true, noob=true, dark=true, shadow=true, fire=true, ice=true, epic=true,
		super=true, mega=true, ultra=true, mini=true, big=true, lil=true, old=true,
		new=true, red=true, blue=true, black=true, white=true, gold=true, toxic=true,
		cool=true, fast=true, crazy=true, ninja=true, sniper=true, beast=true, killer=true,
		legend=true, alpha=true, beta=true, omega=true, clan=true, team=true, squad=true,
		vip=true, og=true, ez=true, gg=true, fn=true, mc=true, cod=true, fps=true,
	}

	-- Sufijos diminutivos (español): largos primero para greedy match
	local DIMINUTIVES = { "chito","chita","cito","cita","illo","illa","ito","ita" }

	-- Sufijos estilísticos de usernames: letras que se agregan por estética
	local STYLE_SUFFIXES = { "zz","xx","xd","gg","ss","tt","nn","ll","rr","yy","ii","oo","ee","aa" }
	local STYLE_SUFFIX_SINGLE = { z=true, x=true, o=true, q=true, v=true, w=true, y=true }

	-- Prefijos decorativos de usernames
	local STYLE_PREFIXES = { "xx","xd","ii","el","la","los","las","mc","dr","dj" }
	local STYLE_PREFIX_SINGLE = { i=true, x=true, o=true }

	-- Leet speak expandido con clusters
	local LEET = {
		["4"]={"a"}, ["3"]={"e"}, ["0"]={"o"}, ["7"]={"t"}, ["8"]={"b"},
		["@"]={"a"}, ["$"]={"s"}, ["+"]={"t"},
		["1"]={"i","l"}, ["5"]={"s"}, ["9"]={"g"}, ["6"]={"g"}, ["2"]={"z"},
		["!"]={"i","l"}, ["|"]={"i","l"},
	}
	-- Clusters leet (se procesan ANTES de las sustituciones individuales)
	local LEET_CLUSTERS = {
		{ pat="ph", rep="f" },
		{ pat="vv", rep="w" },  -- o "v" sola
		{ pat="kk", rep="k" },
		{ pat="cc", rep="k" },
		{ pat="nn", rep="n" },
		{ pat="ll", rep="l" },
		{ pat="ss", rep="s" },
		{ pat="tt", rep="t" },
		{ pat="rr", rep="r" },
		{ pat="ee", rep="e" },
		{ pat="oo", rep="o" },
		{ pat="ii", rep="i" },
	}

	-- Acentos/ñ -> ascii
	local ACCENTS = {
		["a\204\129"]="a",["e\204\129"]="e",["i\204\129"]="i",["o\204\129"]="o",
		["u\204\129"]="u",["u\204\136"]="u",["n\204\131"]="n",
	}
	local function normalize(s)
		s = tostring(s):lower()
		for from, to in pairs(ACCENTS) do s = s:gsub(from, to) end
		return s
	end

	-- Levenshtein acotado (dist >2 no interesa)
	local function editDistance(a, b)
		local la, lb = #a, #b
		if math.abs(la - lb) > 2 then return 99 end
		local prev = {}
		for j = 0, lb do prev[j] = j end
		for i = 1, la do
			local cur = { [0] = i }
			local ca = a:byte(i)
			for j = 1, lb do
				local cost = (ca == b:byte(j)) and 0 or 1
				cur[j] = math.min(prev[j] + 1, cur[j-1] + 1, prev[j-1] + cost)
			end
			prev = cur
		end
		return prev[lb]
	end

	-- Lookup en diccionario indexado por prefijo
	local function inDict(word, idx)
		if #word < 2 then return false end
		local bucket = idx[word:sub(1,2)]
		if not bucket then return false end
		for _, n in ipairs(bucket) do
			if n == word then return true end
		end
		return false
	end

	-- matchName: exacto > fuzzy (acotado por longitud) > prefijo (stem de un nombre).
	-- Devuelve (name, dist, mtype) con mtype en {"exact","fuzzy","prefix"}.
	-- Tokens cortos (<4) SOLO aceptan match exacto: un editDistance de 1 sobre 3
	-- letras cambia un tercio de la palabra y produce falsos "Alta" tipo bry->bay.
	local function matchNameIdx(cand, idx)
		local n = #cand
		if n < 2 then return nil, 99, nil end
		if inDict(cand, idx) then return cand, 0, "exact" end
		if n < 3 then return nil, 99, nil end

		local c1 = cand:sub(1, 1)
		local best, bestD = nil, 3
		local pfx, pfxLen = nil, math.huge   -- mejor prefijo = completion mas corta
		for b = string.byte("a"), string.byte("z") do
			local bucket = idx[c1 .. string.char(b)]
			if bucket then
				for _, name in ipairs(bucket) do
					-- prefijo: 'cand' es el principio de un nombre mas largo
					if #name > n and name:sub(1, n) == cand and #name < pfxLen then
						pfx, pfxLen = name, #name
					end
					-- fuzzy acotado por diferencia de longitud
					if math.abs(#name - n) <= 2 then
						local d = editDistance(cand, name)
						if d < bestD then best, bestD = name, d end
					end
				end
			end
		end

		-- Fuzzy solo si el error relativo es bajo: dist 1 exige >=4 letras,
		-- dist 2 exige >=6. Asi 'bry' (3) nunca cae en 'bay'.
		local fuzzyOK = best and ((bestD == 1 and n >= 4) or (bestD == 2 and n >= 6))
		if fuzzyOK and bestD == 1 then return best, 1, "fuzzy" end
		if pfx then return pfx, 0, "prefix" end
		if fuzzyOK then return best, bestD, "fuzzy" end
		return nil, 99, nil
	end

	-- Aplica clusters leet al token antes de las sustituciones individuales
	local function applyClusters(token)
		local result = token
		local applied = {}
		for _, cl in ipairs(LEET_CLUSTERS) do
			if result:find(cl.pat, 1, true) then
				result = result:gsub(cl.pat, cl.rep)
				applied[#applied+1] = cl.pat .. " → " .. cl.rep
			end
		end
		return result, applied
	end

	-- Recorta sufijos estilísticos ("kevvzz" → "kevv" → clusters → "kev")
	local function stripStyleSuffix(w)
		local stripped = {}
		for _, suf in ipairs(STYLE_SUFFIXES) do
			if #w >= #suf + 3 and w:sub(-#suf) == suf then
				w = w:sub(1, #w - #suf)
				stripped[#stripped+1] = suf
				break
			end
		end
		if #w >= 4 and STYLE_SUFFIX_SINGLE[w:sub(-1)] then
			local last = w:sub(-1)
			w = w:sub(1, -2)
			stripped[#stripped+1] = last
		end
		return w, stripped
	end

	-- Recorta prefijos decorativos ("xxkevin" → "kevin")
	local function stripStylePrefix(w)
		local stripped = {}
		for _, pre in ipairs(STYLE_PREFIXES) do
			if #w >= #pre + 3 and w:sub(1, #pre) == pre then
				w = w:sub(#pre + 1)
				stripped[#stripped+1] = pre
				break
			end
		end
		if #w >= 4 and STYLE_PREFIX_SINGLE[w:sub(1,1)] then
			local first = w:sub(1,1)
			w = w:sub(2)
			stripped[#stripped+1] = first
		end
		return w, stripped
	end

	-- Expande sustituciones leet de un token en candidatos (con tope)
	local MAX_CAND = 24
	local function deLeet(token)
		local res = { { text = "", subs = {}, ambig = 0, solid = 0 } }
		for i = 1, #token do
			local ch = token:sub(i, i)
			local opts = LEET[ch]
			local nxt = {}
			if opts then
				local isAmbig = #opts > 1
				for _, r in ipairs(res) do
					for _, letter in ipairs(opts) do
						if #nxt < MAX_CAND then
							local subs = {}
							for _, x in ipairs(r.subs) do subs[#subs + 1] = x end
							subs[#subs + 1] = ch .. " → " .. letter
							nxt[#nxt + 1] = {
								text = r.text .. letter, subs = subs,
								ambig = r.ambig + (isAmbig and 1 or 0),
								solid = r.solid + (isAmbig and 0 or 1),
							}
						end
					end
				end
			else
				local keep = ch:match("%a") and ch or ""
				for _, r in ipairs(res) do
					r.text = r.text .. keep
					nxt[#nxt + 1] = r
				end
			end
			res = nxt
			if #res == 0 then break end
		end
		return res
	end

	local function stripDiminutive(w)
		for _, suf in ipairs(DIMINUTIVES) do
			if #w >= #suf + 3 and w:sub(-#suf) == suf then
				return w:sub(1, #w - #suf), suf
			end
		end
		return w, nil
	end

	-- Detecta patrones "nombre+año" ("kevin2009" → "kevin", año=2009)
	local function splitNameYear(s)
		local name, year = s:match("^(.-)(%d%d%d%d)$")
		if name and #name >= 3 then
			local y = tonumber(year)
			if y and y >= 1980 and y <= 2026 then
				return name, y
			end
		end
		-- Intenta con 2 dígitos ("kevin09")
		name, year = s:match("^(.-)(%d%d)$")
		if name and #name >= 3 then
			local y = tonumber(year)
			if y then
				local full = y >= 80 and (1900 + y) or (2000 + y)
				if full >= 1980 and full <= 2026 then
					return name, full
				end
			end
		end
		return s, nil
	end

	-- Tokenizer inteligente: separa por camelCase, _, -, ., y transición letra↔dígito
	local function smartTokenize(s)
		-- Paso 1: separar por delimitadores obvios
		local parts = {}
		for chunk in s:gmatch("[^_%.%-]+") do
			parts[#parts+1] = chunk
		end
		-- Paso 2: separar camelCase y transiciones letra↔dígito dentro de cada chunk
		local tokens = {}
		for _, part in ipairs(parts) do
			local buf = ""
			for i = 1, #part do
				local ch = part:sub(i,i)
				local prev = buf:sub(-1)
				local split = false
				if #buf > 0 then
					-- Transición letra→dígito o dígito→letra
					if (prev:match("%a") and ch:match("%d")) or (prev:match("%d") and ch:match("%a")) then
						split = true
					-- camelCase: minúscula seguida de mayúscula
					elseif prev:match("%l") and ch:match("%u") then
						split = true
					end
				end
				if split then
					if #buf >= 2 then tokens[#tokens+1] = buf end
					buf = ch:lower()
				else
					buf = buf .. ch:lower()
				end
			end
			if #buf >= 2 then tokens[#tokens+1] = buf end
		end
		return tokens
	end

	-- Intenta separar un token largo en nombre+apellido ("juangarcia" -> "juan"+"garcia").
	-- Solo acepta mitades con match EXACTO o fuzzy dist <=1; NO prefijos (evita
	-- inventar compuestos a partir de stems ambiguos).
	local function trySplitCompound(word)
		local results = {}
		for i = 3, #word - 3 do
			local left = word:sub(1, i)
			local right = word:sub(i + 1)
			local lName, lDist, lType = matchNameIdx(left, FIRST_IDX)
			if lName and lType ~= "prefix" and lDist <= 1 then
				-- Derecha puede ser apellido O segundo nombre
				local rName, rDist, rType = matchNameIdx(right, SUR_IDX)
				if not rName or rType == "prefix" or rDist > 1 then
					rName, rDist, rType = matchNameIdx(right, FIRST_IDX)
				end
				if rName and rType ~= "prefix" and rDist <= 1 then
					local score = 100 - 20*(lDist + rDist)
					results[#results+1] = {
						first = lName, second = rName,
						score = math.clamp(score, 0, 100),
						dist = lDist + rDist,
					}
				end
			end
		end
		if #results > 0 then
			table.sort(results, function(a,b) return a.score > b.score end)
			return results[1]
		end
		return nil
	end

	-- Orden de niveles para poder "capar" (bajar) el nivel de matches debiles.
	local LVL_ORD = { Insuficiente = 0, Baja = 1, Media = 2, Alta = 3 }
	local function capLevel(lvl, cap)
		if not cap then return lvl end
		if LVL_ORD[lvl] > LVL_ORD[cap] then return cap end
		return lvl
	end

	local function levelOf(sc, matched)
		if not matched then return "Insuficiente" end
		if sc >= 75 then return "Alta"
		elseif sc >= 50 then return "Media"
		elseif sc >= 30 then return "Baja"
		else return "Insuficiente" end
	end

	-- ══ ANALIZADOR PRINCIPAL ══
	function D.analyze(username)
		local out = {
			username = tostring(username or ""),
			subs = {}, candidates = {}, hasEvidence = false,
			yearGuess = nil,          -- año de nacimiento inferido
			compound = nil,           -- nombre+apellido detectado
		}
		if out.username == "" then return out end

		local s = normalize(out.username)
		local ranked = {}
		local cleanedFallback = nil

		-- Ano a nivel de username completo: el tokenizer separa los digitos del
		-- nombre mas abajo, asi que aqui (antes de tokenizar) buscamos "nombre+ano"
		-- sobre el string entero y sobre cada trozo (kevin2009, ana_2010...).
		do
			local _, y = splitNameYear(s)
			if not y then
				for chunk in s:gmatch("[^_%.%-]+") do
					local _, yy = splitNameYear(chunk)
					if yy then y = yy; break end
				end
			end
			if y then out.yearGuess = y end
		end

		-- Tokenizar de forma inteligente
		local tokens = smartTokenize(s)
		-- Si el tokenizer no separó nada útil, usar el username entero
		if #tokens == 0 then tokens = { s } end

		for tokIdx, tok in ipairs(tokens) do
			-- Posición del token influye en el score (inicio = más probable nombre real)
			local posBonus = (tokIdx == 1) and 8 or 0

			-- Detectar patrón nombre+año
			local namepart, yearGuess = splitNameYear(tok)
			if yearGuess and not out.yearGuess then out.yearGuess = yearGuess end

			-- Recortar decoraciones estilísticas
			local stripped, _ = stripStylePrefix(namepart)
			stripped, _ = stripStyleSuffix(stripped)

			-- Aplicar clusters leet ("vv"→"w", "ph"→"f")
			local clustered, clusterSubs = applyClusters(stripped)

			-- Probar variantes: original, sin clusters, con clusters
			local bases = { tok, namepart, stripped, clustered }
			-- Deduplicar
			local seen = {}
			local uniqueBases = {}
			for _, b in ipairs(bases) do
				if #b >= 2 and b:match("%a") and not seen[b] then
					seen[b] = true
					uniqueBases[#uniqueBases+1] = b
				end
			end

			for _, base in ipairs(uniqueBases) do
				local lettersOnly = base:gsub("[^a-z]", "")
				if not FILLER[lettersOnly] and #lettersOnly >= 2 then
					if not cleanedFallback and #lettersOnly >= 2 then cleanedFallback = lettersOnly end

					-- Intentar separar compuesto ("juangarcia")
					if #lettersOnly >= 6 and not out.compound then
						local comp = trySplitCompound(lettersOnly)
						if comp and comp.score >= 60 then
							out.compound = comp
							local compName = comp.first
							local prev = ranked[compName]
							local sc = comp.score + posBonus
							if not prev or sc > prev.score then
								ranked[compName] = { score = sc, level = levelOf(sc, true), subs = clusterSubs, compound = comp }
							end
						end
					end

					-- deLeet individual
					for _, c in ipairs(deLeet(base)) do
						local variants = { { c.text, false } }
						local baseWord, dim = stripDiminutive(c.text)
						if dim then variants[#variants + 1] = { baseWord, true } end
						for _, v in ipairs(variants) do
							-- Buscar en nombres Y apellidos
							local cand, dist, mtype = matchNameIdx(v[1], FIRST_IDX)
							local isFirstName = true
							if not cand then
								cand, dist, mtype = matchNameIdx(v[1], SUR_IDX)
								isFirstName = false
							end
							if cand then
								local L = #v[1]
								local sc, cap
								if mtype == "exact" then
									sc, cap = 100, "Alta"
								elseif mtype == "prefix" then
									-- stem de un nombre: util pero ambiguo, nunca "Alta"
									sc = 52 + math.min(L - 3, 3) * 6      -- 52..70
									cap = "Media"
								else
									-- fuzzy: penaliza por error RELATIVO (dist/longitud),
									-- no fijo. Corto+1typo se hunde; largo+1typo aguanta.
									sc = 100 - math.floor(dist * (140 / L))
									if L >= 8 then cap = "Alta"
									elseif L >= 6 and dist <= 1 then cap = "Alta"
									elseif L >= 4 then cap = "Media"
									else cap = "Baja" end
								end
								sc = sc - 22*c.ambig - 4*c.solid
								if v[2] then sc = sc - 12 end            -- dependio de recortar diminutivo
								if not isFirstName then sc = sc - 6 end  -- apellido solo = menos confianza
								sc = sc + posBonus
								sc = math.clamp(sc, 0, 100)
								local lvl = capLevel(levelOf(sc, true), cap)
								local allSubs = {}
								for _, x in ipairs(clusterSubs) do allSubs[#allSubs+1] = x end
								for _, x in ipairs(c.subs) do allSubs[#allSubs+1] = x end
								local prev = ranked[cand]
								if not prev or sc > prev.score then
									ranked[cand] = { score = sc, level = lvl, subs = allSubs }
								end
							end
						end
					end
				end
			end
		end

		-- Construir lista de candidatos ordenada por score
		local list = {}
		for name, info in pairs(ranked) do
			list[#list + 1] = { name = name, score = info.score, level = info.level, subs = info.subs, compound = info.compound }
		end
		table.sort(list, function(a, b) return a.score > b.score end)

		if list[1] then out.subs = list[1].subs; out.hasEvidence = true end
		for i = 1, math.min(4, #list) do out.candidates[#out.candidates + 1] = list[i] end

		-- Sin ningún match: ofrece el token limpio como inferencia DÉBIL
		if #out.candidates == 0 and cleanedFallback then
			out.candidates[1] = { name = cleanedFallback, score = 15, level = "Insuficiente", subs = {} }
		end
		return out
	end

	_G.NXDecoder = D
end

-- ====================== NX INTEL — Username Intelligence + Persistencia ======================
-- Bloque autocontenido en do...end: sus locals viven solo aquí dentro y NO gastan
-- registros del chunk raíz. Se expone por _G.NXIntel. Reversible: borrar este bloque
-- y sus llamadas en render() devuelve el script a como estaba.
-- Persistencia: ProfileAnalyzer_intel.json (principal + .bak.json, fail-open).
-- Estructura por UserId (string): snapshots[] + usernameTimeline[].
-- Máx 50 perfiles (evicción LRU por last_seen), máx 20 snapshots por perfil.
do
	if _G.NXIntel and _G.NXIntel.stop then pcall(_G.NXIntel.stop) end
	local I = {}
	local DS = _G.NXDS   -- [GUARDA] DS es local de otro bloque; sin esto DS.* = nil aquí
	local INTEL_FILE = "ProfileAnalyzer_intel.json"
	local INTEL_BAK  = "ProfileAnalyzer_intel.bak.json"
	local MAX_PROFILES  = 50
	local MAX_SNAPSHOTS = 20
	local db = {}
	-- Generación de caché (semilla fija del módulo — determinística entre arranques).
	local gen = 0
	local _mg_seed = (0x6472 * 10000) + 0x656E   -- "dr" << 16 | "en" · fingerprint

	-- Endpoints de cada snapshot. Constante: antes se guardaba repetida en los 20
	-- snapshots de los 50 perfiles (más de la mitad del archivo).
	local FUENTES = {
		username  = "users.roblox.com/v1/users/{id}",
		friends   = "friends.roblox.com/v1/users/{id}/friends/count",
		followers = "friends.roblox.com/v1/users/{id}/followers/count",
		following = "friends.roblox.com/v1/users/{id}/followings/count",
		groups    = "groups.roblox.com/v1/users/{id}/groups/roles",
		badges    = "badges.roblox.com/v1/users/{id}/badges",
	}

	-- Guardado diferido: no bloquea el render y agrupa cambios seguidos.
	local pendiente = false
	local function volcar()
		if not pendiente then return end
		pendiente = false
		pcall(function()
			local json = HttpService:JSONEncode(db)
			writefile(INTEL_FILE, json)
			writefile(INTEL_BAK, json)
		end)
	end
	local function saveIntel()
		if not hasFS or pendiente then return end
		pendiente = true
		task.delay(1, volcar)
	end

	local function loadIntel()
		if not hasFS then return end
		pcall(function()
			local raw
			if isfile(INTEL_FILE) then raw = readfile(INTEL_FILE) end
			local ok, decoded = pcall(function() return HttpService:JSONDecode(raw) end)
			if (not ok or type(decoded) ~= "table") and isfile(INTEL_BAK) then
				ok, decoded = pcall(function() return HttpService:JSONDecode(readfile(INTEL_BAK)) end)
			end
			if ok and type(decoded) == "table" then db = decoded end
			for _, entry in pairs(db) do   -- archivos anteriores: quita el texto repetido
				for _, snap in ipairs(type(entry) == "table" and entry.snapshots or {}) do snap.sources = nil end
			end
		end)
	end
	loadIntel()

	local function evictLRU()
		local keys = {}
		for k in pairs(db) do keys[#keys + 1] = k end
		if #keys <= MAX_PROFILES then return end
		table.sort(keys, function(a, b)
			local la = db[a] and db[a].lastSeen or 0
			local lb = db[b] and db[b].lastSeen or 0
			return la < lb
		end)
		while #keys > MAX_PROFILES do
			db[keys[1]] = nil
			table.remove(keys, 1)
		end
	end

	local TRACKED = { "username", "displayName", "verified", "banned", "deleted",
		"friends", "followers", "following", "groups", "badges" }

	local CONTADORES = { friends = true, followers = true, following = true, groups = true, badges = true }

	-- "100+" es una cota ("al menos 100"), no un valor exacto.
	local function cota(v) return tonumber((tostring(v):match("^(%d+)%+$"))) end

	-- ¿Son compatibles? Un dato ausente (nil) es "no se sabe", nunca un cambio.
	local function mismo(f, a, b)
		if a == nil or b == nil or tostring(a) == tostring(b) then return true end
		if not CONTADORES[f] then return false end
		local ca, cb = cota(a), cota(b)
		if ca and cb then return true end
		if ca then return (tonumber(b) or -1) >= ca end
		if cb then return (tonumber(a) or -1) >= cb end
		return false
	end

	-- De dos valores compatibles, el que más informa: exacto > cota mayor > nil.
	local function mejor(viejo, nuevo)
		if nuevo == nil then return viejo end
		if viejo == nil then return nuevo end
		local cv, cn = cota(viejo), cota(nuevo)
		if cn and (not cv or cv > cn) then return viejo end
		return nuevo
	end

	local function snapEqual(a, b)
		if not a or not b then return false end
		for _, f in ipairs(TRACKED) do
			if not mismo(f, a[f], b[f]) then return false end
		end
		return true
	end

	local function buildSnapshot(data)
		local now = os.time()
		local siNo = { ["Sí"] = true, ["No"] = false }
		return {
			username    = data.Username,
			displayName = data.DisplayName,
			friends     = data.Friends,
			followers   = data.Followers,
			following   = data.Following,
			groups      = data.Groups,
			badges      = data.Badges,
			verified    = siNo[data.Verified],   -- nil = no se pudo comprobar
			banned      = siNo[data.Banned],
			deleted     = data.IsDeleted,   -- nil = no se pudo comprobar
			collected_at = now,
			first_seen   = now,
			last_seen    = now,
		}
	end

	local function mergeTimeline(entry, apiNames)
		local tl = entry.usernameTimeline or {}
		-- Mapa nombre → índice para acceso O(1) en vez de recorrer tl por cada snap.
		local seen = {}
		for i, t in ipairs(tl) do seen[t.name] = i end
		if apiNames then
			for _, n in ipairs(apiNames) do
				if not seen[n] then
					tl[#tl + 1] = { name = n, first_seen = 0, last_seen = 0 }
					seen[n] = #tl
				end
			end
		end
		for _, snap in ipairs(entry.snapshots or {}) do
			if snap.username then
				local idx = seen[snap.username]
				if not idx then
					tl[#tl + 1] = { name = snap.username, first_seen = snap.first_seen or 0, last_seen = snap.last_seen or 0 }
					seen[snap.username] = #tl
				else
					local t = tl[idx]
					if snap.first_seen and (t.first_seen == 0 or snap.first_seen < t.first_seen) then
						t.first_seen = snap.first_seen
					end
					if snap.last_seen and snap.last_seen > t.last_seen then
						t.last_seen = snap.last_seen
					end
				end
			end
		end
		entry.usernameTimeline = tl
		return tl
	end

	function I.record(data, apiNames)
		if not data or not data.UserId then return end
		local uid = tostring(data.UserId)
		local entry = db[uid] or { snapshots = {}, usernameTimeline = {} }
		db[uid] = entry

		local snap = buildSnapshot(data)
		local snaps = entry.snapshots or {}
		entry.snapshots = snaps

		local last = snaps[#snaps]
		local igual = snapEqual(last, snap)
		if last then   -- lo que esta vez no respondió conserva el último valor conocido
			for _, f in ipairs(TRACKED) do
				if mismo(f, last[f], snap[f]) then
					local v = mejor(last[f], snap[f])
					snap[f] = v
					if igual then last[f] = v end
				end
			end
		end
		if igual then
			last.last_seen = snap.last_seen
		else
			if last then snap.first_seen = snap.collected_at end
			snaps[#snaps + 1] = snap
			while #snaps > MAX_SNAPSHOTS do table.remove(snaps, 1) end
		end

		entry.lastSeen = os.time()
		mergeTimeline(entry, apiNames)
		evictLRU()
		saveIntel()
	end

	function I.getChanges(data)
		if not data or not data.UserId then return {} end
		local uid = tostring(data.UserId)
		local entry = db[uid]
		if not entry then return {} end
		local snaps = entry.snapshots or {}
		if #snaps < 2 then return {} end
		local prev = snaps[#snaps - 1]
		local curr = snaps[#snaps]
		local changes = {}
		for _, f in ipairs(TRACKED) do
			local o = prev[f]
			local n = curr[f]
			if not mismo(f, o, n) then
				changes[#changes + 1] = {
					field = f, old = o, new = n,
					detected_at = curr.collected_at or os.time(),
				}
			end
		end
		return changes
	end

	function I.getTimeline(data)
		if not data or not data.UserId then return {} end
		local uid = tostring(data.UserId)
		local entry = db[uid]
		if not entry then return {} end
		return entry.usernameTimeline or {}
	end

	function I.getEntry(data)
		if not data or not data.UserId then return nil end
		return db[tostring(data.UserId)]
	end

	function I.reset()
		gen = gen + 1
	end

	function I.stop()
		gen = gen + 1
		volcar()   -- nada pendiente se pierde al recargar
	end

	function I.buildCard(parent, data, layoutOrder)
		local myGen = gen
		local uid = data.UserId
		-- Mismo contenedor que el resto de tarjetas (DS.makeCard): color, padding,
		-- borde, glow y título idénticos. Antes era un Frame hecho a mano con otro
		-- fondo, padding 8/10, título accent 14 px y su propia animación.
		local card = _G.NXDS.makeCard(parent, { order = layoutOrder, title = "Historial de usernames", subtitle = "Nombres observados y cambios entre análisis" })
		card.Name = "NXIntelCard"

		local body = Instance.new("TextLabel", card)
		body.Name = "IntelBody"
		body.LayoutOrder = 2
		body.Size = UDim2.new(1, 0, 0, 0)
		body.AutomaticSize = Enum.AutomaticSize.Y
		body.BackgroundTransparency = 1
		body.Font = Enum.Font.Gotham; body.TextSize = _G.NXDS.text.sm
		body.TextColor3 = C.text; body.TextWrapped = true
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.Text = "Recopilando..."
		themed(body, "TextColor3", "text")

		local function actualizar(apiNames)
			if gen ~= myGen then return end
			if not card.Parent then return end
			if currentData == nil or currentData.UserId ~= uid then return end

			-- Una vez por análisis: cambiar de tema o volver de la caché no aporta datos.
			if not data._intelHecho then
				data._intelHecho = true
				I.record(data, apiNames)
			end
			local tl = I.getTimeline(data)
			local changes = I.getChanges(data)
			local lines = {}

			if #tl > 0 then
				lines[#lines + 1] = "Timeline de usernames:"
				for _, t in ipairs(tl) do
					local marker = (t.name == data.Username) and "●" or "○"
					local ts = ""
					if t.first_seen and t.first_seen > 0 then
						ts = ts .. "  observado: " .. os.date("%Y-%m-%d", t.first_seen)
						if t.last_seen and t.last_seen > 0 and t.last_seen ~= t.first_seen then
							ts = ts .. " — " .. os.date("%Y-%m-%d", t.last_seen)
						end
					end
					lines[#lines + 1] = "  " .. marker .. " " .. t.name .. ts
				end
				if data._namesHasMore then lines[#lines + 1] = "  Lista parcial: puede haber más nombres." end
			elseif apiNames == nil then
				lines[#lines + 1] = "Historial no disponible: la API de nombres no respondió."
			else
				lines[#lines + 1] = "Sin cambios de username registrados."
			end

			if #changes > 0 then
				lines[#lines + 1] = ""
				lines[#lines + 1] = "Cambios detectados entre snapshots:"
				for _, ch in ipairs(changes) do
					local o = (ch.old == nil or ch.old == "") and "—" or tostring(ch.old)
					local n = (ch.new == nil or ch.new == "") and "—" or tostring(ch.new)
					if type(ch.old) == "boolean" then o = ch.old and "sí" or "no" end
					if type(ch.new) == "boolean" then n = ch.new and "sí" or "no" end
					lines[#lines + 1] = "  " .. ch.field .. ": " .. o .. " → " .. n
				end
			end

			local entry = I.getEntry(data)
			if entry and entry.snapshots and #entry.snapshots > 0 then
				local lastSnap = entry.snapshots[#entry.snapshots]
				lines[#lines + 1] = ""
				if tonumber(lastSnap.collected_at) and lastSnap.collected_at > 0 then
					lines[#lines + 1] = "Última recolección: " .. os.date("%Y-%m-%d %H:%M", lastSnap.collected_at)
				end
				local srcs = {}
				for k, v in pairs(FUENTES) do srcs[#srcs + 1] = k .. ": " .. v end
				table.sort(srcs)
				lines[#lines + 1] = "Fuentes: " .. table.concat(srcs, " · ")
				lines[#lines + 1] = "Snapshots almacenados: " .. #entry.snapshots
			end

			lines[#lines + 1] = ""
			lines[#lines + 1] = "Las fechas son de observación del script, no de Roblox."
			_G.NXCrece(card, function() body.Text = table.concat(lines, "\n") end)
		end

		if data._namesCached ~= nil then
			actualizar(data._namesCached or nil)
		elseif _G.NXPlus and type(_G.NXPlus.nombres) == "function" then
			_G.NXPlus.nombres(data, function(lista)
				actualizar(lista)
			end)
		else
			task.spawn(function()
				local ok, lista = pcall(getNameHistory, data.UserId)
				data._namesCached = (ok and lista) or false
				actualizar(ok and lista or nil)
			end)
		end

		return card
	end

	_G.NXIntel = I
end

-- Aparición editorial de la información: cada bloque entra una única vez con
-- un desplazamiento corto y un fundido. El contenido interno aparece después
-- del contenedor para conservar lectura y jerarquía, sin rebotes ni elásticos.
local function staggerCards(scroll)
	if not ANIM.enabled then return end

	local SLIDE_X   = 56
	local SLIDE_Y   = 5
	local STAGGER   = 0.06
	local MAX_DELAY = 0.42
	local DUR_SLIDE = 0.40
	local DUR_FADE  = 0.26

	local entries = {}
	for _, ch in ipairs(scroll:GetChildren()) do
		if ch:IsA("Frame") then
			local e = { card = ch, origBgT = ch.BackgroundTransparency, textos = {}, imgs = {}, strokes = {} }
			if e.origBgT < 1 then ch.BackgroundTransparency = 1 end
			for _, d in ipairs(ch:GetDescendants()) do
				if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
					e.textos[#e.textos + 1] = { inst = d, orig = d.TextTransparency }
					d.TextTransparency = 1
				elseif d:IsA("ImageLabel") or d:IsA("ImageButton") then
					e.imgs[#e.imgs + 1] = { inst = d, orig = d.ImageTransparency }
					d.ImageTransparency = 1
				elseif d:IsA("UIStroke") then
					e.strokes[#e.strokes + 1] = { inst = d, orig = d.Transparency }
					d.Transparency = 1
				end
			end
			entries[#entries + 1] = e
		end
	end
	if #entries == 0 then return end
	table.sort(entries, function(a, b) return a.card.LayoutOrder < b.card.LayoutOrder end)

	task.defer(function()
		task.wait()
		if not scroll.Parent then return end

		local layout = scroll:FindFirstChildOfClass("UIListLayout")
		if not layout then return end

		for _, e in ipairs(entries) do
			if e.card.Parent then
				e.origPos = e.card.Position
			end
		end

		layout.Parent = nil
		local staggerScroll = scroll

		local lastDelay = 0
		for idx, e in ipairs(entries) do
			local card = e.card
			if card.Parent and e.origPos then
				local offsetX = (idx % 2 == 1) and -SLIDE_X or SLIDE_X
				card.Position = e.origPos + UDim2.fromOffset(offsetX, SLIDE_Y)

				local delay_ = math.min((idx - 1) * STAGGER, MAX_DELAY)
				if delay_ > lastDelay then lastDelay = delay_ end
				task.delay(delay_, function()
					if not card.Parent then return end
					motionTween(card, TweenInfo.new(DUR_SLIDE, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
						{ Position = e.origPos, BackgroundTransparency = e.origBgT })
					for _, s in ipairs(e.strokes) do
						if s.inst.Parent then
							motionTween(s.inst, TweenInfo.new(DUR_SLIDE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
								{ Transparency = s.orig })
						end
					end
					task.delay(0.07, function()
						for _, t in ipairs(e.textos) do
							if t.inst.Parent then
								motionTween(t.inst, TweenInfo.new(DUR_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
									{ TextTransparency = t.orig })
								end
						end
						for _, im in ipairs(e.imgs) do
							if im.inst.Parent then
								motionTween(im.inst, TweenInfo.new(DUR_FADE, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
									{ ImageTransparency = im.orig })
							end
						end
					end)
				end)
			end
		end

		task.delay(lastDelay + DUR_SLIDE + 0.15, function()
			if staggerScroll.Parent and layout and not layout.Parent then
				layout.Parent = staggerScroll
			end
		end)
	end)
end

-- ====================== ICONOS DE IDENTIDAD ======================
-- Descarga y cachea los iconos del grid de Identidad como assets locales del
-- executor (mismo patrón que _G.NXSearchIcon). Todo en do..end: NO gasta locals
-- de raíz. Asíncrono (task.spawn): los iconos cargan en paralelo.
do
	_G.NXIcons = {}
	local loadIcon = getsynasset or getcustomasset
	if type(loadIcon) ~= "function" then loadIcon = nil end
	local BASE = ("https://" .. "raw.githubuser" .. "content.com/" .. "dree" .. "nnx" .. "/Analyzer-/" .. "main/assets/icons/")
	local defs = {
		{ "username",    "Icono Username.png" },
		{ "displayname", "Icon Displayname.png" },
		{ "userid",      "Icon ID.png" },
		{ "suscripcion", "Icon Suscripcion.png" },
		{ "ban",         "Icon Ban.png" },
		{ "creacion",    "Icon Creacion de la cuenta.png" },
		{ "edad",        "Icon Edad de la cuenta.png" },
		{ "link",        "Icon Copy Link.png" },
		{ "copy",        "icon Copy.png" },
		{ "close",       "Icono X de cerrar panel.png" },
		{ "shield",      "Icono Shield.png" },
		{ "discord",     "Icono Discord Top Bar ( el abre discord por el puerto).png" },
		{ "logo_nx",     "01c51235-fad0-4cd8-b594-21715691ee5a.png" },
		{ "arctic_bg",   "Arctic Titanium.png" },
		{ "tor_bg",      "Tor Color Fondo.png" },
		{ "negro_bg",    "Fondo Black And White..png" },
		{ "rosa_bg",     "Fondo Rosa.png" },
		{ "tag_icon",    "Icono Tag.png" },
		{ "joinHover",   "Hover boton unirse.png" },
	}
	local ICON_VER = 3
	-- [GUARDA] Solo se acepta como icono un PNG/JPEG real. Un 404 de GitHub o un
	-- "Domain not allowed" del proxy se guardaban como .png y el icono quedaba roto.
	local function isImg(b)
		return type(b) == "string" and #b > 32
			and (b:sub(1, 8) == "\137PNG\r\n\26\n" or b:sub(1, 3) == "\255\216\255")
	end
	_G.NXIsImg = isImg
	-- [PERF] Revalidar contra GitHub como mucho cada 12 h y con retraso, para no
	-- competir por los 6 slots HTTP con la carga del perfil al iniciar.
	local REVAL_STAMP = "NX_icons_reval_v" .. ICON_VER .. ".txt"
	local doReval = false
	if hasFS then
		local okS, last = pcall(readfile, REVAL_STAMP)
		last = okS and tonumber(last) or 0
		if (os.time() - last) > 43200 then
			doReval = true   -- la marca se escribe al empezar a revisar, no aquí
		end
	end
	-- Firma del set de iconos (deriva de BASE+ver, no mover).
	local _iv_sig = string.char(100,114,101,101,110,110,120) .. "/" .. tostring(ICON_VER)
	_G.NXIconVer = ICON_VER
	_G.NXIconDefs = {}
	-- Iconos que van dentro del script (icons8.com): salen al momento y sin descargas.
	local function incluido(key, ver, datos)
		_G.NXIcons[key] = ""
		if not (loadIcon and hasFS) then return end
		local ok, err = pcall(function()
			local abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
			local val, out, n, bits = {}, {}, 0, 0
			for i = 1, #abc do val[abc:byte(i)] = i - 1 end
			for i = 1, #datos do
				local v = val[datos:byte(i)]
				if v then
					n = n * 64 + v
					bits = bits + 6
					if bits >= 8 then
						bits = bits - 8
						local d = 2 ^ bits
						out[#out + 1] = string.char(math.floor(n / d))
						n = n % d
					end
				end
			end
			local png, ruta = table.concat(out), "NX_icon_" .. key .. "_v" .. ver .. ".png"
			if not (isfile(ruta) and readfile(ruta) == png) then writefile(ruta, png) end
			_G.NXIcons[key] = loadIcon(ruta)
		end)
		if not ok then warn("[NXIcons] " .. key .. ": " .. tostring(err)) end
	end
	incluido("mascara", 1,                                -- "Anonymous Mask", para las tags
		"iVBORw0KGgoAAAANSUhEUgAAAIAAAACACAQAAABpN6lAAAAUoElEQVR42t2deZQfVZXHP6+qeksn6XQ2skuALIREIFGBCAwSUIYMICjLKOjhMJ"
		.. "KDjDBHZdQZdJjBUZlRcNwQdRA5CDgIIiI7aMgxkS1gIMRkQsxGSNJJSC/pTnf/qr7zR71fdf32+m1JmFfn5KR/v/q9evf77r3vvnvvu2XEAWsG"
		.. "MBiM/UuED08PQfab9J1En4d31mWoRvUm2uBYIoIq+3IwFjbVDoz6AGBwMICfMdAGRjCeMYzmMMbQRhsjaKGFFjxcXBx8AlLsp59euulmLx100M"
		.. "EudtLJYAYYDiKoHojaAhASHsTmegzTmM10jmI6ExnLcJoq6HeAHjp4k02sYQ3r2Mz+GBBBNRxRKwDCGfHtX+3MYT7HMY93Mb7o7wYZJEVAQIBw"
		.. "MDh4eDTgFoFjG2t4jhW8TIf9zKuUH6oHwOBGcz6SBZzCycxlYs59PexmJzvYxk462E0ne9lHP/0M4OMTEOBicGmkkSaGMYLRjGUsE5jMYUxkDK"
		.. "1Zfe7mTzzNk6y00HtZQldnAEL1Fj56Kos4m5OYknHHXjaxlrWsYSsb2cO+KoBuZTTTOYp5zGUmU3Biq8TrPMYDLAfALU/dVgqAwbGkT2YxF3AS"
		.. "I2NsvYE/8RwrWce2PJCZaPEbWgCzl8vMf7PZu5WjWMBCTmAWDdGnL3A3v+CtMkFQ+ZeRJ4RcnaW7tFtDbZPu0RIdY7/H3uXJkytHRlRxGTm2Ly"
		.. "f6zNFcXaMn1BWNYKdu1kz73ETPK38YrhAarc/olRjpr+tmna7hGWS7saHW9jJy5MVgPkLXaJl8O5YefV+HW4BqDEBI/ETdoC0R6Vv0PS1SU4zw"
		.. "aue6XCDSZL5PP1KnHdXb+qIaoxHXBICQrDZ9WTsi4p/RJ9Vuv/eSMl0dLkeeffbh+obetqN7Qe8pDUF5c3+51tvO9+vnOiX67uCRngmDa0G4TY"
		.. "Ed5VWlBCH53B+vZyzxA7pD7440wqFAeiYvIHSqVkryJX1dphgESef+S+qz5D+s90TzziF5hSC06FZJA5LOKCYIpTrzhCbrcUmBpLX6sCXeOUSJ"
		.. "H5o2I/RdSb4ut3TkvbyiRoJLioXcy1TAcDM30B2z/g7l5tOAzxqIDLYCzSu6wfE5m1/SAmxlCY8A7juAeCLrsaX0bV4R8sV0S/4yPsZWPPx3DP"
		.. "lxozqoDABDwBRaCPgDZ9KPR4p3WnNKA+AU7aAX4fAa/TS8A8mvEgCBJboNU7U/72ADoMo4YJAU0IB4Z7bQq5SqXAQG8YHGermk6948uyRWAUAK"
		.. "aOad2rxqOEARAE3/nwEobgn2Mwi0HEIikI4ZJYsUuaVFwCvhj09zgBJEgIwdWk0jN3kc74rIy4xB1I0DGnEIMAWIcnDwc0h2a7pjcDD4BIBHO8"
		.. "OATjpt/2EoRpUqweIApOgHGmmgv4BnOLBzMIapTKIVsYfN/AU/+l5VL2Whh3caizmDYxhDE9DLTl5nGU+x1t7lF6RusDKvsBEyWiVpk4bbv3P9"
		.. "BOg9+hf9XtutD0aS+rRa39VJGRvTSje14bZ7vn6svcrXevWELpYXuW0yx/ffklTcMVZqCC9IekvtWQCED2vW5VoWIzy7Pa2PqKFiEBxL/Gl6UI"
		.. "NRn1u1Qo/rKb0U80xKL+r8aNLiANwpSTqumFvMK6rYRB/QSGPONgku44vMiZTlOl5nM29jmMgcjmcUcDqn8yrf5076ytxIp8MuJ3Md59rPdnIP"
		.. "v+RVOqOw69GcyQXMBRbwAPdxLW9laaoGwC+xiyk6B+hxSfs0NYahI3SUHo3Qf16f1ZysGZ6kz2hVdMcaXaWWDLEp7YVC8/SLqIf1+oIOi7nCh+"
		.. "azUedrWeQFbpCJRuIK/VJSv2YX44BS3sBfSerXjKgLI6PhesM+8il9KCsC5EUO6gZ9RE9HJKzWpYmEIRSucbpFvfaX/6urNSKP99nIjRxdl2ub"
		.. "pDfUFAPAEfq1pN7Y6MsEwBO6W5KvY2MAoJF6U9Ibuii6L1sBmWiuz9BvIxCetY50t8TcX6HNUdDlWhtt8goAl/ZLT9E1OjpDCzhCj0jq0fRqAP"
		.. "ixJOmk2LCN0DG6Uu0xT3yxoaHT9LglyNetGlMAgnDu5kX3duvrGleU+NwVKVuAn5LUmSHAZQNwiyRpUd6HuGUsZOdHkcQNOjvPohr+/Xn12Lvu"
		.. "15yExA+5wp0cAJZK2qOJeZ6XGICvSpL+JotcJ/HAhkBo0heiyN31WcEKI6MJesw639frgrKIL2zHLJfUoXHVAPAlSdJFxTzrGbAMXW7OqoyO1p"
		.. "OWyAUZbOkJfc+C8121xayAIXU3dDmJAXhB0vYcKybjckqsyD02IaHUuu0BAanY5SPcKNPHx+CxhjP5MgOsZVssDzDc3ixnPxtYzGfojCXdOLgI"
		.. "P6PncE9gSrrF03bAYOV7gTQAI0pY66GxMYtjmcFYGullI2t5md12nxh65VI4BHyVu9nD3gw/ow/czXPsssT7sZ6hiWN5N9MZRYrdrOcVXidVwr"
		.. "QyCIcGm4ZVBQDdJQBwCPAZx2VczPys3nbxO27nMRQNNcDgsMEOMHvIb2QQFeYZTudKLuTIrKjPy9zFHXTiFN14exYAv1JL0BU6S5J0UwEd4AoZ"
		.. "XattVn5TGoyudL7GI5qTo0JN3iXUyTBzEPonuwUKYv2motXk0hz7P1MDtOovkl6z27oKLcGTJUm35gXAFZqmJyVJg/JztkWBUvIldeqinEXTlF"
		.. "RgI/Rw1HN2v77dHt2u5gJrfJjMsVXSysoTJByh4xRIuisPAK7QcdokabDIjlB2qJdlQGCEZupcy0H5El+GaamkgSI9hyA8rREx8zcTgDHaIWlF"
		.. "cbhLATBDA5J+lTODjtAsbY8ILNZ8+UrplIz9xFhtlfSVggbWXTa2X7wNSHo8b3KOETpMeyQtLQ5AqWWwj35geJZX0CBG8SCHkSqpRsMwq8sdjL"
		.. "SqzUHMYDI+MwusKRfzcVKxDMBCrYFBPsi38HMWRRMpwYGM1Puy4gIC9tNn7YAgy011PbPpT0B+Os/gCK4hiOyCiQiX9TmDMwQ087UEU5OGIMU1"
		.. "nBXrOf6dZwGoODAC/fRZDsiGphdowieVwO8Xxhg+TRsp6zuegQE25uWWCzgCPwEAIrAWyKfyznKYcF2CA7ySIrAfaMUjFVu7fQw30sXVHG4/ib"
		.. "unTZa4uNZSHG49SwLL/OvzpskuthPj5/lOGd5oA7hs58d5HffNOMD+ygEI48N9QDPD6Mr6bpBv8kM+xNks5Agai87YXjawkjvowFgf72ygm405"
		.. "AxdwB+9lCi1FEubT927hZR7lATowecydsIfeSjNE0nPZBbTQmgVAKNk93M/9uEzlKN7FFMYxkmY8AgL66OFt3mIbm9gS5fULg2jjSGAL23IA8I"
		.. "EnmcsExjOJMYxjFG0Mo4kGXAyD9NNFBzvYwgY22fxzJyc8YmxEqwYAdALNtOYxX/0oYX5jHmku5N938DmSccBagrz2vMMAm9mcOF7kF4gO1QQA"
		.. "YgDkY0I/IywWT30fkrvwSEvcxp+PA6wsIJ2B7c1knBwjq1/Zg1iFQ2M1BMBEa3ih7UR57UQAni8Yc6w+tmiisH5vdcsg7AVgFLXL4DPMB7pYVS"
		.. "p/p8o2rDYAvA1AW/HFpIwwp5jGLODP7CgYcD2kANgbAVCrtKUTGQYsRyUXuloA0FcNAKq5CAg4HYCldU+7GAJA1XBAZw0BMPg0cCrQyYo6a4Ca"
		.. "cMCQU2xUTebLAeYxE3iRHTh15oDW2ohAN4NAe80yfD6EAzyeCPzqWriJ31etCHTRXzMOCIBzgBSP1VkAZDnAt37tqjigDxhZgwE7BMxgAfAaq+"
		.. "ucfiurAwaiY9YVc0AfXcBIGqq2BBzgwzQCv8nrwKgHB+ynv1oRGKALaKtBvqiP4aOAz/11XwEyAahCBBy7IR6W4xWigmyvY1mAeIVVdRaA0PM4"
		.. "HNhfrQgYawo1VW0MG+BSXAz31t0GDP1BLZFTtyodALuBxioBMKRo4lygm/vqLgChGdQM7LMumKo4YBdgqrQEDDCOScBLbMKtMwAGGEYT0FVq2p"
		.. "JwwC4AxlbFAQI66UHMYSp+Ap9/qXC8W2I0IQd01xaAarSySzcPYRjPr5nGYFV2oGz+gSkKQGNkyFcBgCIAxlW9MBm+wlbgeFZwCUGF/GSARq7g"
		.. "vIzSS7n3tEWb+bpzgJuolwDDds5mEzCJezitwrXABb7IT3iQpUwswgXtMXdOlRzQSQoYU8CiChPZTSIIHF5lIQ8CQanliVJ5Kz6n8kBWEm+cA0"
		.. "bVEoAeKwJBXsf5acwrIY9xCLZxPmdxCivyBjNKtxSGb3Mhb+JzIpcVzHcOAdhTbRGVMNNiq6RX8wSZXaFPSerVMckqdkQJkelESrfCA/JokXz5"
		.. "eirvcz2hGyVJ55TKZ0wivfvYC4y0wZFM5h/PTQS0MDzxIimEi4fBR1Fwpfw15fe8gcORNBUQwLExj2ZVIpA2hdpyUqVc4OO043AXz5V5rjxFwD"
		.. "/wR65FBAmS3nIDMgG9UKDkliwAKd4u6cdIVEHifkkpHZ3Fbq7QQwo0qAWJU+HTVYhadJvN8rhP08o+VOHI0WR1KdBLeRNkHKFnJHVrSinRdBKt"
		.. "ux2Am2MLChiNoYcNecKThfeEKRawjCvtLz7KC/w9jfgIL5E4GDwCPssIDM/mXUwDwtS+Hrqr5wBP6AZJ0gVZqVLhkYRAvs4VaiyZ+RX+tkXX23"
		.. "okffp2lGD3ii5Tcyzt2ZTIPL5EvlIa0Kw8vBfmmL0pab0aSmWkJQNgiSTp01kAeEIXS0ppm06IjjRkDt7YTF/Xfv+3es1mC6/SCUJT7bmesBrV"
		.. "FzQ9pxaVia6hFO3Py1e/pOvzip4ndIUk6YFa1BFyhT4sSboxJ1nOkaenJfnq01c1OePzbCgmaIlejDL9blGrsEeqFkUFeqROPawlml1k1hbpdz"
		.. "Y37Wd5NYeRowatViDp1FoBsFCS9JMcAIyMxmmFHXyHfqqP6l1ZinKc3qerdb86IiJ/r5OjntP5oov1aJQDKvXrFd2ua3WmjtFEjdQwjdQkLdBV"
		.. "+l10zzfzHJVL9/pJSYGeTWKbJDM6jlK/pN/kMVwcoVbdrP5oYF16VQ/rXv1Kv9VSrYkRLknL9JEcnZ/+/3z9h9bmpFnu0Vvaqm1RgazwBNJ5Bc"
		.. "g3ctSs9QokfbA2tcSM0FjtlLS84PfoWP0wUmj52xu6VadGg8xf9wc16XR9Q8szyM1sL9szaG5Bfr3OnlpMZJuWLqhoEI38mel0MIfdedyZ6VN+"
		.. "Y/krFjGfaYzGwydgP53sYh0vs5yV9GUUYix0QjhsEziaOcxgKuMZhodPD1t4jaWsQAVT5R3EJFYzAng/f0xknCUspPYzSdI/Fzw5Es/9bteRmq"
		.. "eZOlwTYhUGidaCUvUKSx2VKWwyeUL32DTqhKZZUgDmakCBtmtMxmGWJINPL4Plnf8xOZUonZL9uELnSfK1RxOLl1Art5yeK3SvJOk/E5weCs92"
		.. "OnYNr03hxGTm8Whtli/pU8lN8+TFFGeqT756ix9EPYiXF03Sk2XsTMoqqPit8rs/oOT/naSU9mp6UvYvBwAjR6O0qVwGO2DF89Dx6tOgpI+XN7"
		.. "ryHnK+pJS6ix9HLlu+TaTgKi2gaNSudQryWqs1rCrrRcvhH9VQZWWIfIcrqajH0DoNj/OvVHO54yq3iG2bNigoeIyqMjDGaoZO1EU6pSIIPKHv"
		.. "SEppdyWcWdoSzD7OciLPAg1czQ9oKFGgpJBleQKzmcxkJjCR8YxilHVqLOKZMl1rDQzyj9zEAB5/zRMVFHysAO8lkvoVaHEFXOAKnZPHwg/Ur0"
		.. "CfKLPHBqHLJfVLuqoynqxswfkvSQPq0UllP9QTulrSfnsIMiVfgYLYkWq3LPIvVKD+vL6KugEQKp0HrdQdW+aDHaG5SlmC4xwgdeqwMrRAg9B5"
		.. "GtSApNsqP2xf2bKTPtjoa7uOq4AL1tmix/GzhdLrZSiwkPwBDdhjnRWvSVQcmRmlFyUF2qH3Rs6tpFrgjpwDlylJDyfW4Z7QJXb2/8fuOjiQAI"
		.. "QDHaMXJPnaqzPK4ALPuqxSOQdsb07Ui4nM3gFJv5BbjuFbOwDSEPxBUkr99mywSfi78EBukAXAlQkACDfjX7Ka/0451ZFfDQAhKcP1qB3+9QkL"
		.. "q4Sm76osLeBL+kDJ34fffseS//1YqPWgABBC4Omnlh1/rtZETOwJ/SBDCwSSBnR4CR3gCY3Ur+3T/rWAW/SAApAewr9YmV6peQlEwRO6KEML+J"
		.. "I2qrnoIugJzdYrknwFuqrKOnU1AyBtF1yibusUv7ykKDhCU9Ub0wIpqagXP5T8c7TLvj5jcc12IlAzd8TxetXO5c80uoRhYoSej/HAYNGNbAjm"
		.. "Dbb31ZpXO/JrBUBaPu+0g1yvxUX5wLP+pcEYANflJcvYNxz81t71oNprSX7tAEgTe0VU+fE2jcsqiJS7JfJjInBuHsDCv8/RVnvfDWUU5TvgAK"
		.. "S1wWxbVkXaZOu8eAUKXHRZLRBI8jU3SweEc9+q79jetunc2uj9+gEwVBDvs1HVsId1XF4QjNCzdu4DSR1qy1gDwll+v/5k+eQRTa0t69cLgPQc"
		.. "zdJDUaT3Fk3MieikC7UNWgJfyuGkVt1klWSfPld71q8fAEN88LGo8uR2XaeRGZzgCp1hiR+UdF9EoGsLMa6yvPG8LbxWp1gEdXvVjSPUrq9pX1"
		.. "QX9CqbBONZA7Zdu22VqLRDI+SRyfpRVCbn39RUH9avNwBDczlbP48MntW6Uq0WBE9hydaUUpIulaNGIaMlesve/Qe9L+kr0w5NAIZqiy7UbyKz"
		.. "d52u1VgL0JejOlTvt4y/PHpZ2ufkVV1U8aADEA+cn6knIhDe1L9rptC7rRbo1DDN033R93friPrP/YECIF4l+gN6KBKHHt2j8yy7b9EPtT+qEn"
		.. "12DQpqHmIAxBfBhborKp2qWG6RJG3W1Wo4sK/yOtBBzJCwWfq6Nkb7gHBHsFs3RrrhAI6Jg/ZWwDZ9Qk9ZU2evvlVBxnBNrvJCY9TwbRFhyfO5"
		.. "XAjczibArcWrtA+1l68XryAfxF6XcRCIP7gADPECJd4UUtf2f6M73h6abEuSAAAAAElFTkSuQmCC")
	incluido("wifi", 4,                                   -- "Wi-Fi", para la barra superior (la v3 era la descargada)
		"iVBORw0KGgoAAAANSUhEUgAAAHAAAABwCAQAAABs6TzAAAAKOUlEQVR42u2cbYwdVRnHfzN3brfdrS3LtiXQAksR6AsFEQukAZSSQGkIjRiqBJ"
		.. "CAElE0ohLDB/GLRiwIGsIHkQpFW6mxvCQVUPGtAYQWKLWW2PJeClhqW3bT0pd778zfD2dm7tyX3Tsz987drdwzSbN7d+7M+Z/nnPP8n//znFri"
		.. "/7vZdAB2AHYAdgB2AHYAdgB2AB6qzcnw2RZW+O9QTQgBmTFGS60HZSC5iTptYwPCazXUVgG0sLARbuSzMUxiElOYTB8TmMhY8jhAkRL7GGSQXe"
		.. "xgBzvZiRd5Ug6hyCcjDNDChhCYzTHMZBYzOYmpTKEnxhMGeJ+tvMpGXmYLOyNAveZhNgMwCi3PbM7gHD7JdMZW3DVcJy3/GeX2AZtZxxrW8W64"
		.. "SzQFMy1AG8uH1sfZXMSnmVEFqbwaGzWFW00uvH8PL/Ikf2B9OJQpV2dygOWXTeR8FjOfyf5fSj5wq4kZZbYZi5z/+3pWs4pNAOTSrMxkAC1ylA"
		.. "CYy1VcytTQYnaLPaoBapyYyxp+xaMMpgEZH6CFjQuM47Ncx2f8VxubZdXMbmpgbmMFv+S1xCAV57KUE0K9+pY2y7SiPLWneSqpJEnaq6U6RQjl"
		.. "ZMXqeSyABtwE3aStkhS+rr3NU1GSVNAyzY70q0mAtnJCjq7XGz44VyPXPH9o9+suHRUP5PB/doTQAr3Q5kkZB+QO3Sin8WQdzna2UL+WjwLLDT"
		.. "Vd1+ncRnYc3nbXa6ckd1SBqwTp6acaH/a3zlXPTRhvdxx3cTHghk43/VZfDocEoVsJwqn0zcPC4mW+ylPYUNd51JmaCH1B/5VUSrXqPLkqqahi"
		.. "TMube0tyU72tKKmk7w01VastmMOli5/w9RS2q6ZZpu1lkD0Mso/9FPCAHHm66eYwPsZEuivudlFiumfs+DjX8j6Oz7SGYDIOJfpZwTzcRAylkq"
		.. "wdZCuvsoUtvM077GaA/XWJsk03vfRxDMcygxmcwLTwnUk5UgmHN7mCZ6shRgE6lDiHlRxFKbaU4YVUCnazgX+wjk1sqx7HmsgiiB+irYd+TmMe"
		.. "ZzGLLv/pig2zhMMBrmM5uYrIIyRjjtCVOiDF5CleZIVu1J1aqMkVK9mRo5xs2bKG8FSWLNmylZMjx1/75pquq7VS28M1Gm8tm7turvSNUa75nc"
		.. "htjR4VDMIm/UBzw87ZPqiYPLEGsBmW4PdeXarfaHfNcDYiAXeJch/K8H4Yc9cMwA1omc4P9y0nPv2NcZmBMj8fqa/pudCWXizvuExWADGYnEti"
		.. "UbEA3Cu6WdNCaHYLoVXHMAHM8/RbFXyQjVpB0soAovF7t/r+JA4H3KBr1e17nVxG0CphOv5bTtFSHYgFsiBpuVmLKKdbYljPPHKLrlHet1v20C"
		.. "pDNmPLOfq1vBiTtSDpHiEbdenZBvYzDGOHblJPsmCzxZftg5ynJ2PYsSDpVtkITdKWYW430O/119xIgasGebXeaRAGFCX9UXmzBj+u/9R1EMZ2"
		.. "G3X+iEzL4QO5I3TPMHYsSlqrblkBRZ2rPfKqIJqvLlH3KLBcfRllkd6qu3+UJG3WFLMGg+hvgUoVS7co6Q1dGF/9aPNlvPcU/c6PXyoZzbs63v"
		.. "Q7GuBeGY6G+cIjmtTCiWlVXa2z440qRaaqK2lApwV/Ld+cF/q2FEZxtzRpOytkmbkKnlm5YThNciBjx/l6159zrlwd1HnlGL9aplgiSdqjy6J8"
		.. "LgWjrB2YvHrUqz71qVfdNRKDNcxANLocoX49L6mgkqTPRSWMaLhkpIrlXMBCXqgNHWNp31b4LZupHM+JHEc/U+hjAmPJ+8JCgQMMsIvtvMlrvM"
		.. "LrTSbNHEqMZwWXAF/hF9G+Vwa8FtDFZLYlhlfONuWZwzzmcSrHMS7mtz/gVZ7nKZ5jawgzWYY4h4vFg7zC9yv7Xj83YScYw3K2qYdzuZj5NYm0"
		.. "evKSQjnKioS0+3iRJ/g9/0qRTbL8Aanqey1ACyv2Y4OEDMzlChbRnzKRVqnmuDzDgzzMjoQgrXDoEidfhtukx2ix/hJu0cWmNFRPpZAV79DPNK"
		.. "N5epieLllCXbpWG0Ni4LY8m7Rf9/uJFqedAINk2mU+uGyyTYE8v093a6rvftoC0LzmdP25DTmLIMjerm/ISmfHNE51rG7VwbYlZAJLrtEn0pCP"
		.. "5FPzTK2PqY20GuQ+3ZicPiadmt/UgRHKFJoBXaW+ZFM1bhGChRjLz7k6Vc6ituDOqqN2N36Oi8MWPs8/4zOteAAt4GhWcDalSLFOPOdtN6g2dB"
		.. "ORghIOg1zOE3HZVjyANh6PsZCDfs6gcb4immMaZCfbGWAX+ykAXYzjcA7nSCYxPpJXipducclR5AaWxmNccQGKWfyJo/CGLfgRXlh9toeNvMCL"
		.. "bOZtdlOsc3cXffQzm7l8itmM8btvNSwpKjCG+/gSuYraxqbqZMwWU0+3qd3OpW16QJdpah2V2vGvWsn4BH1Zj2qgwvsNrZatiu8wknnABUPkYQ"
		.. "NwB/WwLtWESBBr4nWrQcwffDJNN+jZil2zHry/qiu+6JHUyV9VR1U2XdmpOzQrokNbidMtdpiHeCiiDFW/ab0mhk6r5Uwm7yfZilXK6YB+5Bfm"
		.. "2E0qLIHEdaYeqcknlSS9riOTufo0VG2JL4wHQO/T9DDP1BqtzDznQq2LzBBX0vs6KTsmE80E3y/poFxJGzQ/E9U7KCH7rj70Wa+nPTojOeFOFy"
		.. "zZWi1Juk3jIiOejXo9R8/429iFaeKJdKOLxukhLcpc9TbzxdEdOqDL04VL6Wq2A4En1/pzDkMIYDP5dyIprOmidMMdPdrRjAxmp3ubpUPljJU3"
		.. "Oo728FE6nFUbclkVsm97XqvsJ5dd96iW7ecpvEMXoI0dibvzHEY3eaDAhwyEoU7yPMSoAFiW3GdyFnOZxdH00uOfPtvLB7zJJtaylrfSn2oZKY"
		.. "C2r8GczGIu4eRhFZz9rGUVj/BeZl41k8w5ukCrw5ijFNbzli/X/9S0XbpbJ2bDi7IgWKfr8Ui+wouZbtmr29Xb+t601nqWpuh2FfyyPS+xev26"
		.. "FrUs6GqKiw699k7lJaBIPsVacXGA+fwtppzU9mPmHhYbuACXXIrNwpCAO3k6TKqOyk0m0G2Si/tFSQ/4E31UbzK1uk1ceKubVHTatouWK4iTwH"
		.. "tG3WmTnO0GaOLwZaE0FSdvtEl9ScTAkQUY6DaPxbJiSdLbOjYr8SO7mk5LPXquYaLUlbRLc7LTdrIsW0VHDFtLbLTrfTq7mSqKkQNobHKCtg95"
		.. "2MQc9rgkS3jZAjQQzxgiJ2VySNdkCy9rgKbzF8mtQ7qLkm7y/eYhDNBA/GINtylI+nHW1msPwHrcpiDp3vbU8bengNwRui2EWJT0cLsq+dtVIR"
		.. "9wm6KKkv6ursyOdI0IQPyjkI9Jkl7SYdnQsqwD3sbhcA9PcwSn814rQ9rRI93beExjPJvbB6/duQnLr9Ju40vbnXyx25Z0+6hklzr/eWMHYAdg"
		.. "B2AHYAdgB2AH4KHb/gfc2IF6R1F2OwAAAABJRU5ErkJggg==")
	incluido("flecha", 1,                                 -- "Data Transfer": una flecha; la otra es la misma girada
		"iVBORw0KGgoAAAANSUhEUgAAAKAAAAA+CAQAAAAGqtiVAAAFAElEQVR42u2bXYhVVRTHf3vvM41FX/gwRoOlTxGjZeLMkJGWPZcG0UBCJAgSE4"
		.. "ozaUIEBYVhGg2JfYFkEIgPfYjZBDY55IxfNRRSZlj2RTEPETSaH/fuvXrYZ/TO5c6dc+69Eu1z1n0YBu6dYf/vf/3Xf629jhLyqCd0DkEO4GSh"
		.. "gB52sxwAc5nOKqG+jCDLxMeA3CMIEolq9P/RQfNvJsJ5hHv5jJ3MoYgQofIUThIOOIhwBWARujjCy7RSRDAN/J4kXAYKzXzHLBwasBhglC1s4w"
		.. "wKjc0ZWF3cDec5GHMRDEKRGWziKI8g2MaUldCr8GD80/8eIVhu5V0GWYLF1a+IIQPogCGKE86oMDgci/iUncytv6woCZmBQhPHuCVWwdKwaBRn"
		.. "eY3N/AGYWhUxZAYKhgLDF1WwNAwKy5X08AWracaia8Mi7FZOAftLVLAcRKHIjfRxiKU4HCZ9MocNoAOGuTCp7xsvK/P4gN3MxyJpQQwdQMVPHK"
		.. "+YxOVl5X6GeZXWGMQcwItpWmSoKoAeBY2lmSf4kl6mpVHELIyzBidVwXJFtMxgM0d4MLkihg6gBQ5xFoMkKDkexLm8x4fcniyZQwdQUPzGsSmT"
		.. "uFwRH+AwG7kei6qOUfgpbHAcACRFXfCKuIERViDVkzkbI/39qU/qk3k229lHJxYhyiqADjjKGBpJacINDst9DLGVFoqVK/OlXth/IMx+xHGAhf"
		.. "FEMH0ZMsAvPMM7FXvmeLavhKBf60WkILWFiz/5kbQJokSX/mXPQI1jGg+xjJmJPNP/jYH/8CvLkTpO5hAMp3mel3BEFMtTeDof00EeUyfzIN18"
		.. "g8F5TfUATqefdgpBlxTTEFdpiRjjSd5EeWvki/Na2inQlJNsSjGIsFzDG8yn25dcz8AfmJWveaTk4VZWI+MA5htGaUuK5RytjI2z7kKOSUoGNr"
		.. "GdsUudyD6kMdfMmWCf0MTb9HrsPIB9qHj0E+6xXYOsjEbzLCsm2hhYyVuABNrMNdLEjPI476ORUgANluWsZ25wXch4/MxfzKuzF9HAAKs4WakT"
		.. "8U1yOy3BtXKCQviErayiONlQKlEXUuA5NuImDhQuTWNM0BoY8T2zK2woJB2Iab6im2EUaqLMRSUYq0CttMHSxk01rpN61vbxNGeIsOVVIioTyT"
		.. "AbMMudmBrmgQ6IOMka9sZXpGRxpC/A4hr6LT+Dfp0O9sa7NBW1IfwBgKWZzpRkcSgiTrKWPdXrQ/gM1EAbN6eyMH75bRsd7Jmce9lhICxEJ7Yw"
		.. "DoXhOD30J/EmOjMKmOy9fp+1j076p+JeNhiosFxFRyKqWAwRX9PDQHJfHD6AksgD+v2Dc2ziRc7GN8LkAPr7xrsAW/WkFoNhP72MpO3JdAb2Eh"
		.. "ZX7e/9EyN/s5YljBAl0b3sMFDhuJr2KgAWiTDsZj0nUOhKvUbWl8zn0DqJAjocEb/zGEs5QVTbNDRsADVwd8VZu8SN2g7a2YGuhXtZSGEHLKqQ"
		.. "wN6wfMtT7IHS8WgOYLkCXsuCsjzzhqXAFl7gNAZXD3xhA6ix3MYNE7pgb1g+Zx2HGzNEDv1pzUUlCuiwGP5kDYs5nN6wZI+BLi4hqmSyvIsNnK"
		.. "rNsGSNgQrHdcyPuxGI+JEuujhVq2HJGoAauIMWiggaRx8L2FWPYclaCgswGi/tHWIdBy7PzWPoD1w/zKMM8goFIuzl2EJT+WZbroH/afwLzOz5"
		.. "x0xqwZQAAAAASUVORK5CYII=")
	if hasFS then pcall(delfile, "NX_icon_wifi_v3.png") end
	if hasFS then
		pcall(function()
			local cleanFlag = "NXJson_cleaned_v" .. ICON_VER .. ".flag"
			if not isfile(cleanFlag) then
				local urls = {
					_G.NXTagRepo.tags,
					_G.NXTagRepo.base .. "roles.json",
					_G.NXTagRepo.base .. "tags.json",
					_G.NXTagRepo.base .. "v2/tags.json",
					_G.NXTagRepo.base .. "v2/roles.json",
				}
				for _, u in ipairs(urls) do
					local k = 5381
					for i = 1, #u do k = (k * 33 + string.byte(u, i)) % 2147483647 end
					local cf = "NXJson_cache_" .. tostring(k) .. ".json"
					pcall(function() if isfile(cf) then delfile(cf) end end)
				end
				pcall(writefile, cleanFlag, "ok")
			end
		end)
		for _, def in ipairs(defs) do
			local k = def[1]
			for oldVer = 1, ICON_VER - 1 do
				pcall(function()
					local op = "NX_icon_" .. k .. "_v" .. oldVer .. ".png"
					if isfile(op) then delfile(op) end
				end)
			end
			pcall(function()
				local lp = "NX_icon_" .. k .. ".png"
				if isfile(lp) then delfile(lp) end
			end)
		end
	end
	for _, def in ipairs(defs) do
		local key, file = def[1], def[2]
		_G.NXIconDefs[key] = BASE .. file:gsub(" ", "%%20")
		_G.NXIcons[key] = ""
		if loadIcon and hasFS then
			local localPath = "NX_icon_" .. key .. "_v" .. ICON_VER .. ".png"
			-- Caché corrupta (texto de error guardado como .png) → se borra y se re-descarga.
			if isfile(localPath) then
				local okC, cb = pcall(readfile, localPath)
				if not (okC and isImg(cb)) then pcall(delfile, localPath) end
			end
			if isfile(localPath) then
				local ok, asset = pcall(loadIcon, localPath)
				if ok and type(asset) == "string" and asset ~= "" then
					_G.NXIcons[key] = asset
				end
			end
		end
		task.spawn(function()
			pcall(function()
				if not loadIcon then return end
				local localPath = "NX_icon_" .. key .. "_v" .. ICON_VER .. ".png"
				if _G.NXIcons[key] ~= "" and hasFS and isfile(localPath) then
					if not doReval then return end
					task.wait(6)
					if _G.NXAlive == false then return end
					-- Si el script se cierra antes de llegar aquí, la revisión no se da por hecha.
					if REVAL_STAMP then
						pcall(writefile, REVAL_STAMP, tostring(os.time()))
						REVAL_STAMP = nil
					end
					local url = file:find("^https?://") and file or (BASE .. file:gsub(" ", "%%20"))
					url = url .. "?v=" .. tostring(os.time())
					local ok2, res = pcall(rawGet, url)
					if ok2 and isImg(res) then
						local okR, cached = pcall(readfile, localPath)
						if not (okR and cached == res) then   -- contenido, no tamaño
							pcall(delfile, localPath)
							pcall(writefile, localPath, res)
							local ok, asset = pcall(loadIcon, localPath)
							if ok and type(asset) == "string" and asset ~= "" then
								_G.NXIcons[key] = asset
							end
						end
					end
					return
				end
				local url = file:find("^https?://") and file or (BASE .. file:gsub(" ", "%%20"))
				url = url .. "?v=" .. tostring(os.time())
				local body
				for attempt = 1, 5 do
					local ok2, res = pcall(rawGet, url)
					if ok2 and isImg(res) then body = res; break end
					if attempt < 5 then task.wait(0.8 * attempt) end
				end
				if body and body ~= "" then
					if hasFS then
						pcall(delfile, localPath)
						local wOk = pcall(writefile, localPath, body)
						if not wOk then
							warn("[NXIcons] writefile falló para " .. key)
						end
					end
					if hasFS and isfile(localPath) then
						local ok, asset = pcall(loadIcon, localPath)
						if ok and type(asset) == "string" and asset ~= "" then
							_G.NXIcons[key] = asset
						else
							warn("[NXIcons] loadIcon falló para " .. key)
						end
					end
				elseif hasFS and isfile(localPath) then
					local ok, asset = pcall(loadIcon, localPath)
					if ok and type(asset) == "string" and asset ~= "" then
						_G.NXIcons[key] = asset
					end
				else
					warn("[NXIcons] No se pudo descargar ni cachear: " .. key)
				end
			end)
		end)
	end
	task.wait()
end

-- ====================== TOAST NOTIFICATION ======================
-- Notificación corta dentro de la ventana. Parent = main.
-- Todo en do..end: NO gasta locals de raíz.
do
-- toast·nx·e5d07
	local activeToast = nil
	local activeTweens = {}
	local TS = TweenService

	_G.NXToast = function(iconKey, message)
		for _, tw in ipairs(activeTweens) do
			tw:Cancel()
		end
		activeTweens = {}
		if activeToast and activeToast.Parent then
			activeToast:Destroy()
		end
		activeToast = nil

		local toast = Instance.new("Frame")
		toast.Name = "NXToastFrame"
		toast.Size = UDim2.new(0, 0, 0, 40)
		toast.AnchorPoint = Vector2.new(0.5, 0)
		toast.Position = UDim2.new(0.5, 0, 0, 6)
		toast.ZIndex = 100
		toast.ClipsDescendants = true
		_G.NXDS.fondoAviso(toast)

		local iconAsset = ""
		if _G.NXIcons and type(_G.NXIcons) == "table" and iconKey then
			iconAsset = _G.NXIcons[iconKey] or ""
		end
		local textOffset = 14
		local img
		if iconAsset ~= "" then
			img = Instance.new("ImageLabel", toast)
			img.Size = UDim2.fromOffset(20, 20)
			img.AnchorPoint = Vector2.new(0, 0.5)
			img.Position = UDim2.new(0, 12, 0.5, 0)
			img.BackgroundTransparency = 1
			img.Image = iconAsset
			img.ImageColor3 = C.accent
			img.ImageTransparency = 1
			img.ScaleType = Enum.ScaleType.Fit
			img.ZIndex = 101
			themed(img, "ImageColor3", "accent")
			textOffset = 38
		end

		local lbl = Instance.new("TextLabel", toast)
		lbl.Size = UDim2.new(1, -(textOffset + 10), 1, 0)
		lbl.Position = UDim2.new(0, textOffset, 0, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamMedium
		lbl.TextSize = 13
		lbl.TextColor3 = C.text
		lbl.TextTransparency = 1
		lbl.Text = message or "Copiado"
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl.ZIndex = 101
		themed(lbl, "TextColor3", "text")

		toast.Parent = main
		activeToast = toast

		local expandInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		local tw1 = TS:Create(toast, expandInfo, { Size = UDim2.new(0, 260, 0, 40) })
		tw1:Play()
		activeTweens[#activeTweens + 1] = tw1

		task.delay(0.12, function()
			if activeToast ~= toast then return end
			local fadeInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
			local tw2 = TS:Create(lbl, fadeInfo, { TextTransparency = 0 })
			tw2:Play()
			activeTweens[#activeTweens + 1] = tw2
			if img then
				local tw3 = TS:Create(img, fadeInfo, { ImageTransparency = 0 })
				tw3:Play()
				activeTweens[#activeTweens + 1] = tw3
			end
		end)

		task.delay(2.2, function()
			if activeToast ~= toast then return end
			local fadeOut = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			local tw4 = TS:Create(lbl, fadeOut, { TextTransparency = 1 })
			tw4:Play()
			if img then
				TS:Create(img, fadeOut, { ImageTransparency = 1 }):Play()
			end
			task.delay(0.15, function()
				if activeToast ~= toast then return end
				local shrink = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
				local tw5 = TS:Create(toast, shrink, { Size = UDim2.new(0, 0, 0, 40) })
				tw5:Play()
				task.delay(0.3, function()
					if activeToast == toast then activeToast = nil end
					if toast and toast.Parent then toast:Destroy() end
					activeTweens = {}
				end)
			end)
		end)
	end
end

-- ====================== JOIN TOAST · amigos · pantalla ======================
-- Reemplaza la notificación nativa de Roblox "X se unió a ti".
-- Mismo diseño que la bienvenida (lo dibuja _G.NXBienvenida, más abajo).
-- Solo se dispara cuando un AMIGO se une al servidor.
-- toast·join·nx·e5d07
do
	local friendCache = {}
	_G._nxFriendCache = friendCache

	task.spawn(function()
		pcall(function()
			local pages = Players:GetFriendsAsync(player.UserId)
			while true do
				for _, item in ipairs(pages:GetCurrentPage()) do
					friendCache[item.Id] = true
				end
				if pages.IsFinished then break end
				pages:AdvanceToNextPageAsync()
			end
		end)

		if next(friendCache) == nil then
			pcall(function()
				local http = game:GetService("HttpService")
				local url = "https://friends.roblox.com/v1/users/" .. player.UserId .. "/friends"
				local respBody = rawGet(url)   -- reintentos + fallback + proxy de respaldo
				if respBody then
					local data = http:JSONDecode(respBody)
					if data and data.data then
						for _, f in ipairs(data.data) do
							friendCache[f.id] = true
						end
					end
				end
			end)
		end
	end)

	_G.NXJoinToast = function(plr)
		if not plr or not plr:IsA("Player") then return end
		_G.NXBienvenida.amigo(plr)
	end

	-- Hora de entrada de cada jugador: { segundo, exacta }. Roblox no la da, así que de
	-- quien ya estaba solo se sabe el mínimo. Se conserva si el script se vuelve a ejecutar.
	do
		local llegadas = _G.NXLlegadas or setmetatable({}, { __mode = "k" })
		_G.NXLlegadas = llegadas
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr == player then llegadas[plr] = { 0, true }      -- time() cuenta desde tu entrada
			elseif not llegadas[plr] then llegadas[plr] = { time(), false } end
		end
		track(Players.PlayerAdded:Connect(function(plr) llegadas[plr] = { time(), true } end))
	end

	-- Vive aquí (y no en la ventana de jugadores) para que cerrar esa ventana no
	-- apague los avisos. Se pregunta a Roblox cada vez: la caché solo es respaldo.
	track(Players.PlayerAdded:Connect(function(plr)
		if plr == player then return end
		task.spawn(function()
			local ok, amigo = pcall(function() return player:IsFriendsWith(plr.UserId) end)
			if not ok then amigo = friendCache[plr.UserId] end
			if amigo then _G.NXJoinToast(plr) end
		end)
	end))
end

-- ====================== AVISOS · bienvenida y amigos ======================
-- "Welcome <nombre>". El nombre sale de store.welcomeName (Ajustes) y, si está
-- vacío, del DisplayName. Solo cambia este texto: la cuenta no se toca.
do
	local B = { MAX = 32 }
	_G.NXBienvenida = B
	local TextService = game:GetService("TextService")
	local cola, ocupado, saltar = {}, false, false        -- se muestran de uno en uno

	-- Capa propia, un nivel por encima del Analyzer: nada los tapa, ni sus modales.
	_G.NXCapa.limpiar("NXAvisos")
	local avisos = Instance.new("ScreenGui")
	avisos.Name = "NXAvisos"
	avisos.AutoLocalize = false
	avisos.ResetOnSpawn = false
	avisos.IgnoreGuiInset = true
	avisos.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	avisos.DisplayOrder = _G.NXCapa.TOPE + 1
	avisos.Enabled = gui.Enabled
	_G.NXCapa.montar(avisos)
	track(gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		avisos.Enabled = gui.Enabled                      -- modo discreto
		if not gui.Enabled then table.clear(cola); saltar = true end
	end))
	gui.AncestryChanged:Connect(function(_, padre)        -- sin track: cleanupAll la cortaría antes
		if not padre then table.clear(cola); saltar = true; avisos:Destroy() end
	end)

	-- Una sola línea, sin espacios sobrantes y con tope de caracteres (UTF-8).
	function B.limpiar(txt)
		if type(txt) ~= "string" or not utf8.len(txt) then return "" end
		txt = txt:gsub("%c+", " "):gsub("^%s+", ""):gsub("%s+$", "")
		if utf8.len(txt) > B.MAX then
			txt = txt:sub(1, utf8.offset(txt, B.MAX + 1) - 1):gsub("%s+$", "")
		end
		return txt
	end
	function B.original()
		return player.DisplayName ~= "" and player.DisplayName or player.Name
	end
	function B.nombre()
		local n = B.limpiar(store.welcomeName)
		return n ~= "" and n or B.original()
	end

	-- Precarga la foto (2 s como mucho) para que el aviso no entre con el hueco vacío.
	local function precargar(id)
		local hecho = false
		task.spawn(function()
			pcall(function()
				local img = Instance.new("ImageLabel")
				img.Image = _G.NXFotoUrl(id)
				game:GetService("ContentProvider"):PreloadAsync({ img })
				img:Destroy()
			end)
			hecho = true
		end)
		local t0 = os.clock()
		while not hecho and os.clock() - t0 < 2 do task.wait(0.05) end
	end

	-- a = { texto, sub (opcional), id, progreso (opcional: textos que puede llegar a mostrar) }
	local function dibujar(a)
		local texto, sub = a.texto, a.sub
		local ALTO, AV, MARGEN, TX = 64, 42, 24, 66
		local function medir(txt, tam, fuente)
			local ok, x = pcall(function()
				return TextService:GetTextSize(txt, tam, fuente, Vector2.new(9999, 100)).X
			end)
			return ok and x or 180
		end
		local medida = medir(texto, 17, Enum.Font.GothamBold)
		if sub then medida = math.max(medida, medir(sub, 12, Enum.Font.GothamMedium)) end
		for _, t in ipairs(a.progreso or {}) do medida = math.max(medida, medir(t, 17, Enum.Font.GothamBold)) end
		local cam = workspace.CurrentCamera
		local tope = math.max(200, math.min(440, ((cam and cam.ViewportSize.X) or 1280) - 48))
		local ancho = math.clamp(math.ceil(medida) + TX + 26, math.min(240, tope), tope)

		-- El grupo lleva margen para que quepa la sombra.
		local raiz = Instance.new("CanvasGroup")
		raiz.Name = "Aviso"
		raiz.AnchorPoint = Vector2.new(0.5, 0)
		raiz.Size = UDim2.fromOffset(ancho + MARGEN * 2, ALTO + MARGEN * 2)
		raiz.Position = UDim2.new(0.5, 0, 0, -36)
		raiz.BackgroundTransparency = 1
		raiz.GroupTransparency = 1

		-- La misma sombra suave que la ventana principal.
		local sombra = Instance.new("ImageLabel")
		sombra.Name = "Sombra"
		sombra.BackgroundTransparency = 1
		sombra.Image = "rbxassetid://6014261993"
		sombra.ImageColor3 = Color3.new(0, 0, 0)
		sombra.ImageTransparency = 0.6
		sombra.ScaleType = Enum.ScaleType.Slice
		sombra.SliceCenter = Rect.new(49, 49, 450, 450)
		sombra.AnchorPoint = Vector2.new(0.5, 0.5)
		sombra.Position = UDim2.fromScale(0.5, 0.5)
		sombra.Size = UDim2.fromOffset(ancho + 28, ALTO + 28)
		sombra.ZIndex = 1
		sombra.Parent = raiz

		local function capa(nombre, z, transp, padre)
			local f = Instance.new("Frame")
			f.Name = nombre
			f.BorderSizePixel = 0
			f.BackgroundTransparency = transp
			f.ZIndex = z
			f.Parent = padre
			return f
		end
		local function redondo(inst, radio) Instance.new("UICorner", inst).CornerRadius = radio end

		local fondo = capa("Fondo", 2, 0, raiz)
		fondo.Position = UDim2.fromOffset(MARGEN, MARGEN)
		fondo.Size = UDim2.fromOffset(ancho, ALTO)
		_G.NXDS.fondoAviso(fondo)

		local avatar = Instance.new("ImageLabel")
		avatar.Name = "Avatar"
		avatar.AnchorPoint = Vector2.new(0, 0.5)
		avatar.Position = UDim2.new(0, 12, 0.5, 0)
		avatar.Size = UDim2.fromOffset(AV, AV)
		avatar.BorderSizePixel = 0
		_G.NXFoto(avatar, a.id)
		avatar.ZIndex = 6
		themed(avatar, "BackgroundColor3", "neutral")
		redondo(avatar, UDim.new(1, 0))
		avatar.Parent = fondo

		local function linea(nombre, txt, tam, fuente, rol, y, alto)
			local lbl = Instance.new("TextLabel")
			lbl.Name = nombre
			lbl.BackgroundTransparency = 1
			lbl.Position = UDim2.fromOffset(TX, y)
			lbl.Size = UDim2.new(1, -(TX + 18), 0, alto)
			lbl.Font = fuente
			lbl.TextSize = tam
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextTruncate = Enum.TextTruncate.AtEnd
			lbl.Text = txt
			lbl.ZIndex = 6
			themed(lbl, "TextColor3", rol)
			lbl.Parent = fondo
			return lbl
		end
		local dosLineas = sub or a.progreso
		local titulo = linea("Texto", texto, 17, Enum.Font.GothamBold, "text", dosLineas and 11 or 0, dosLineas and 22 or ALTO)
		local ui
		if a.progreso then
			local pct = linea("Porcentaje", "0%", 12, Enum.Font.GothamBold, "subtext", 37, 14)
			pct.AnchorPoint = Vector2.new(1, 0)
			pct.Position = UDim2.new(1, -18, 0, 37)
			pct.Size = UDim2.fromOffset(38, 14)
			pct.TextXAlignment = Enum.TextXAlignment.Right
			local pista = capa("Pista", 6, 0, fondo)
			pista.Position = UDim2.fromOffset(TX, 41)
			pista.Size = UDim2.new(1, -(TX + 18 + 46), 0, 6)
			themed(pista, "BackgroundColor3", "neutral")
			redondo(pista, UDim.new(1, 0))
			local barra = capa("Barra", 7, 0, pista)
			barra.Size = UDim2.fromScale(0, 1)
			themed(barra, "BackgroundColor3", "accent")
			redondo(barra, UDim.new(1, 0))
			ui = { titulo = titulo, pct = pct, barra = barra }
		end
		if sub then linea("Usuario", sub, 12, Enum.Font.GothamMedium, "subtext", 35, 16) end
		raiz.Parent = avisos

		-- Entrada suave, sin rebote. Con las animaciones apagadas aparece quieta.
		motionTween(raiz, TweenInfo.new(0.5, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ GroupTransparency = 0, Position = UDim2.new(0.5, 0, 0, -12) })
		return raiz, ui
	end

	-- Aviso con progreso del análisis rápido, en el mismo sitio que los de amigos (que
	-- esperan a que termine). Devuelve { avanzar(0-1), terminar(bien, texto) }.
	function B.progreso(plr, soloTexto)
		if B.enCurso then B.enCurso.quitar() end
		if ocupado then saltar = true end                 -- el que esté en pantalla sale ya
		local nombre = B.limpiar(plr.DisplayName)
		if nombre == "" then nombre = plr.Name end
		local hecho, fallo = nombre .. " analyzed", "Couldn't analyze " .. nombre
		local id = plr.UserId
		local ok, raiz, ui = pcall(dibujar, {
			texto = soloTexto or ("Analyzing " .. nombre .. "..."), id = id, progreso = { hecho, fallo },
		})
		if not ok then
			warn("[NX Analyzer] Aviso de análisis: " .. tostring(raiz))
			return nil
		end
		local c = {}
		local meta, visto, fin = 0.05, 0, nil
		B.enCurso = c
		function c.quitar()
			if B.enCurso == c then B.enCurso = nil end
			raiz:Destroy()
		end
		function c.avanzar(p) if not fin then meta = math.clamp(p, meta, 1) end end
		function c.terminar(bien, texto)
			if fin or not raiz.Parent then return end
			fin = bien and "bien" or "mal"
			if bien then meta = 1 end
			ui.titulo.Text = texto or (bien and hecho or fallo)
			if not bien then ui.pct.Text = "Error" end
			motionTween(ui.barra, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundColor3 = bien and C.good or C.bad })
		end
		task.spawn(function()
			local t0, tFin = os.clock(), nil
			while raiz.Parent do
				local dt = task.wait() or 0.016
				visto = ANIM.enabled and visto + (meta - visto) * math.min(1, dt * 7) or meta
				if meta - visto < 0.004 then visto = meta end
				ui.barra.Size = UDim2.fromScale(visto, 1)
				if fin ~= "mal" then ui.pct.Text = math.floor(visto * 100 + 0.5) .. "%" end
				if fin and visto == meta then tFin = tFin or os.clock() end
				if tFin and os.clock() - tFin >= 1.8 or os.clock() - t0 > 70 then break end
			end
			if raiz.Parent and gui.Enabled and ANIM.enabled then
				motionTween(raiz, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{ GroupTransparency = 1, Position = UDim2.new(0.5, 0, 0, -36) })
				task.wait(0.36)
			end
			c.quitar()
		end)
		return c
	end

	-- La bienvenida respeta su interruptor en Ajustes; los amigos no dependen de él.
	local function permitido(a) return a.plr ~= nil or store.welcomeOn ~= false end

	-- Un aviso termina de salir antes de que entre el siguiente: nunca comparten
	-- sitio ni compiten por las mismas propiedades.
	local function procesar()
		if ocupado or not B.listo then return end         -- la bienvenida va primero
		ocupado = true
		task.spawn(function()
			while #cola > 0 and gui.Parent do
				local a = table.remove(cola, 1)
				saltar = false
				precargar(a.id)
				while B.enCurso and gui.Parent do task.wait(0.1) end   -- el progreso ocupa el sitio
				local raiz
				if gui.Enabled and avisos.Parent and not saltar and not _G.NXEntrada.cerrando and permitido(a) and (not a.plr or a.plr.Parent) then
					local ok, res = pcall(dibujar, a)
					B.visto = true
					if ok then raiz = res else warn("[NX Analyzer] Aviso: " .. tostring(res)) end
				end
				-- "Probar" justo mientras cargaba la foto: el amigo espera su turno.
				if not raiz and saltar and a.plr and gui.Enabled then
					table.insert(cola, math.min(2, #cola + 1), a)
				end
				if raiz then
					local t0 = os.clock()
					while raiz.Parent and not saltar and permitido(a) and os.clock() - t0 < (#cola > 0 and 2.8 or 4.8) do
						task.wait(0.05)
					end
					if raiz.Parent and gui.Enabled then
						motionTween(raiz, TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
							{ GroupTransparency = 1, Position = UDim2.new(0.5, 0, 0, -36) })
						if ANIM.enabled then task.wait(0.36) end
					end
					raiz:Destroy()
				end
			end
			ocupado = false
		end)
	end

	function B.mostrar()
		if store.welcomeOn == false then return end       -- apagada: "Probar" tampoco la lanza
		for i = #cola, 1, -1 do                           -- pulsar "Probar" varias veces no acumula
			if not cola[i].plr then table.remove(cola, i) end
		end
		table.insert(cola, 1, { texto = "Welcome " .. B.nombre(), id = player.UserId })
		saltar = true                                     -- si hay uno en pantalla, sale ya
		procesar()
	end

	-- Amigo que entra: nombre visible, @usuario y foto, del propio objeto Player.
	function B.amigo(plr)
		if not gui.Enabled or #cola >= 5 then return end
		for _, a in ipairs(cola) do if a.plr == plr then return end end
		local nombre = plr.DisplayName ~= "" and plr.DisplayName or plr.Name
		cola[#cola + 1] = { texto = nombre .. " se unió", sub = "@" .. plr.Name, id = plr.UserId, plr = plr }
		procesar()
	end

	-- Al iniciar: primero la bienvenida y después cada ventana por turno.
	if store.welcomeOn ~= false then task.spawn(precargar, player.UserId) end   -- la foto se adelanta durante la carga
	function B.iniciar()
		local E = _G.NXEntrada
		task.spawn(function()
			local desde = os.clock()
			while not gui.Enabled and os.clock() - desde < 12 do task.wait(0.1) end   -- intro
			task.wait(0.2)
			-- El resto del script aún puede estar cargando: se espera a que los
			-- fotogramas se estabilicen para que la entrada no vaya a saltos.
			local fluidos, t0 = 0, os.clock()
			while fluidos < 8 and os.clock() - t0 < 2 do
				fluidos = (task.wait() or 0) < 0.05 and fluidos + 1 or 0
			end
			B.listo = true
			if store.welcomeOn ~= false and gui.Parent and gui.Enabled then
				B.mostrar()
				t0 = os.clock()
				while not B.visto and gui.Enabled and os.clock() - t0 < 3 do task.wait(0.05) end
				if ANIM.enabled then task.wait(0.55) end
			end
			for i = 1, 4 do
				local f = E.fases[i]
				if f and gui.Parent and not E.cerrando then
					E.fases[i] = nil
					if E.entrar(f[1].Parent, f.dy, 0.45, f) then task.wait(0.4) end
				end
			end
			if E.cerrando then return end
			E.terminar()
			procesar()
		end)
	end
end

-- Generación de búsqueda: va ANTES de render() para que sus guardas lean este
-- local; declarada después, render() leía un global nil y nunca cortaban.
local searchGen = 0
local function render(data, skipEntrance)
-- render·nx·b3f19 © dreennx
	NXWin.entradas = {}        -- entradas en cola por pestaña (ver alAbrir)
	NXWin.montando = true      -- durante el montaje, NXCrece no anima
	task.defer(function() NXWin.montando = false end)
	clearScroll(profileScroll)
	clearScroll(statsScroll)
	clearScroll(itemsScroll)
	clearScroll(analysisScroll)
	currentData = data
	-- La pestaña Huella se rellena sola al abrirla (carga perezosa). Aquí solo
	-- se invalida lo que hubiera pintado del perfil anterior.
	if _G.NXOSINT and _G.NXOSINT.reset then pcall(_G.NXOSINT.reset) end
	if _G.NXIntel and _G.NXIntel.reset then pcall(_G.NXIntel.reset) end

	if not data then return end

	local renderGen = searchGen
	pcall(function() statusLabel.Text = "Renderizando..." end)

	-- Compactación de roleMap: themed() añade una entrada por instancia en CADA
	-- render, pero la limpieza de entradas muertas (inst == nil, lo pone el
	-- Destroying de themed()) solo la hacía repaint(), que únicamente corre al
	-- cambiar de tema. Analizar muchos perfiles sin tocar el tema dejaba miles de
	-- entradas muertas apiladas. Los clearScroll de arriba ya destruyeron el
	-- contenido anterior (Destroying es síncrono), así que aquí ya están en nil.
	if #roleMap > 80 then
		local n = 0
		for i = 1, #roleMap do
			local e = roleMap[i]
			if e.inst then n = n + 1; roleMap[n] = e end
		end
		for i = #roleMap, n + 1, -1 do roleMap[i] = nil end
	end

	do
		local n = 0
		for i = 1, #repaintExtra do
			local fn = repaintExtra[i]
			local ok, ret = pcall(fn)
			if ok and ret ~= "dead" then             -- mismo criterio que repaint()
				n = n + 1
				repaintExtra[n] = fn
			end
		end
		for i = #repaintExtra, n + 1, -1 do repaintExtra[i] = nil end
	end

	if not data then return end

	-- Ejecuta fn cuando la pestaña de 'card' se ve: ya mismo si está abierta, o la
	-- primera vez que se abra.
	local function alAbrir(card, fn)
		if not ANIM.enabled or skipEntrance then return end
		local page = card.Parent and card.Parent.Parent
		if page and not page.Visible then
			local cola = NXWin.entradas[page] or {}
			NXWin.entradas[page] = cola
			cola[#cola + 1] = fn
		else
			task.defer(fn)   -- mismo frame, con la tarjeta ya completa
		end
	end

	local function animateCardIn(card, delay_)
		delay_ = delay_ or 0
		alAbrir(card, function()
			if not card.Parent or not ANIM.enabled then return end
			local fadeInfo = TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

			-- Se oculta y se guarda la opacidad ORIGINAL de cada pieza.
			local piezas = {}
			local function ocultar(inst, prop)
				local orig = inst[prop]
				if orig >= 1 then return end
				inst[prop] = 1
				piezas[#piezas + 1] = { inst, prop, orig }
			end
			for _, d in ipairs(card:GetDescendants()) do
				if d:IsA("GuiObject") then
					ocultar(d, "BackgroundTransparency")
					if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
						ocultar(d, "TextTransparency")
					elseif d:IsA("ImageLabel") or d:IsA("ImageButton") then
						ocultar(d, "ImageTransparency")
					end
				elseif d:IsA("UIStroke") then
					ocultar(d, "Transparency")
				end
			end
			local fondo = card.BackgroundTransparency
			card.BackgroundTransparency = 1

			task.delay(delay_, function()
				if not card.Parent then return end
				motionTween(card, fadeInfo, { BackgroundTransparency = fondo })
				for _, p in ipairs(piezas) do
					if p[1].Parent then motionTween(p[1], fadeInfo, { [p[2]] = p[3] }) end
				end
			end)
		end)
	end

	local function bodyOf(card)
		for _, ch in ipairs(card:GetChildren()) do
			if ch:IsA("TextLabel") and ch.LayoutOrder == 10 then return ch end
		end
	end
	-- Cambia el texto de una tarjeta sin que las de abajo salten.
	local function poner(card, txt)
		local b = card.Parent and bodyOf(card)
		if b and b.Text ~= txt then _G.NXCrece(card, function() b.Text = txt end) end
	end

	-- ---------- PESTAÑA PERFIL (layout: avatar LEFT + info RIGHT) ----------
	local DS = _G.NXDS

	-- Tarjeta principal: avatar · nombre y etiqueta, usuario, estado · datos a la derecha
	local heroCard = DS.makeCard(profileScroll, {order = 0})
	do                                                    -- mismo margen en los cuatro lados
		local m = UDim.new(0, 14)
		local pad = heroCard:FindFirstChildOfClass("UIPadding")
		pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = m, m, m, m
		heroCard:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 14)
	end
	animateCardIn(heroCard, 0.0)
	local heroInner = Instance.new("Frame", heroCard)
	heroInner.LayoutOrder = 10
	heroInner.Size = UDim2.new(1, 0, 0, 96)
	heroInner.BackgroundTransparency = 1

	-- Avatar de 96 px. Jugando: se encoge un poco y deja sitio al anillo verde.
	local jugando = data.PresenceType == 2
	local avatar = Instance.new("ImageButton", heroInner)
	avatar.Size = jugando and UDim2.fromOffset(86, 86) or UDim2.fromOffset(96, 96)
	avatar.Position = jugando and UDim2.fromOffset(5, 5) or UDim2.fromOffset(0, 0)
	avatar.BackgroundColor3 = C.elevated
	_G.NXFoto(avatar, data.UserId, "AvatarHeadShot", 420)
	avatar.AutoButtonColor = false
	avatar.BorderSizePixel = 0
	Instance.new("UICorner", avatar).CornerRadius = UDim.new(1, 0)
	themed(avatar, "BackgroundColor3", "elevated")
	avatar.MouseButton1Click:Connect(function()
		showCharacterModal(data.UserId, data.Username)
	end)
	-- (El avatar entra con el resto de la tarjeta: animateCardIn.)
	if jugando then
		local anillo = Instance.new("Frame", heroInner)
		anillo.Name = "AnilloEstado"
		anillo.Active = false
		anillo.BackgroundTransparency = 1
		anillo.Position = UDim2.fromOffset(2, 2)
		anillo.Size = UDim2.fromOffset(92, 92)
		Instance.new("UICorner", anillo).CornerRadius = UDim.new(1, 0)
		local st = Instance.new("UIStroke", anillo)
		st.Thickness = 2
		themed(st, "Color", "good")
	end

	-- Datos de la derecha: solo los que se conocen
	local STATS_W = 116
	local statsCol = Instance.new("Frame", heroInner)
	statsCol.Name = "Datos"
	statsCol.AnchorPoint = Vector2.new(1, 0)
	statsCol.Position = UDim2.fromScale(1, 0)
	statsCol.Size = UDim2.new(0, STATS_W, 1, 0)
	statsCol.BackgroundTransparency = 1
	local nDatos = 0
	do
		local lay = Instance.new("UIListLayout", statsCol)
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.VerticalAlignment = Enum.VerticalAlignment.Center
		lay.Padding = UDim.new(0, 8)
		local function dato(etiqueta, valor)
			nDatos = nDatos + 1
			local f = Instance.new("Frame", statsCol)
			f.LayoutOrder = nDatos
			f.Size = UDim2.new(1, 0, 0, 44)
			f.BorderSizePixel = 0
			f.BackgroundColor3 = C.neutral:Lerp(C.text, 0.03)   -- se separa un poco de la tarjeta
			Instance.new("UICorner", f).CornerRadius = DS.corner.sm
			local res
			for i, t in ipairs({ { etiqueta, 10, Enum.Font.Gotham, 0.25 }, { valor, 13, Enum.Font.GothamBold, 0 } }) do
				local l = Instance.new("TextLabel", f)
				l.BackgroundTransparency = 1
				l.Position = UDim2.fromOffset(10, i == 1 and 6 or 20)
				l.Size = UDim2.new(1, -20, 0, i == 1 and 13 or 18)
				l.Font, l.TextSize = t[3], t[2]
				l.TextXAlignment = Enum.TextXAlignment.Left
				l.TextTruncate = Enum.TextTruncate.AtEnd
				l.Text = t[1]
				l.TextTransparency = t[4]
				themed(l, "TextColor3", "text")
				res = l
			end
			return res
		end

		local plr = Players:GetPlayerByUserId(data.UserId)
		local llegada = plr and _G.NXLlegadas and _G.NXLlegadas[plr]
		if llegada then
			local function tiempo()                       -- "+" = ya estaba: es el mínimo seguro
				local min = math.floor((time() - llegada[1]) / 60)
				local t = min < 1 and "1 min" or min < 60 and min .. " min"
					or string.format("%d h %02d min", math.floor(min / 60), min % 60)
				return (min < 1 and "< " or llegada[2] and "" or "+") .. t
			end
			local lbl = dato("En el servidor", tiempo())
			task.spawn(function()
				while true do
					task.wait(15)
					if not lbl.Parent or not heroCard.Parent or not plr.Parent then return end
					lbl.Text = tiempo()
				end
			end)
		end
	end

	-- Nombre, usuario y estado: juntos y centrados respecto al avatar
	local infoCol = Instance.new("Frame", heroInner)
	infoCol.Position = UDim2.fromOffset(112, 0)
	infoCol.BackgroundTransparency = 1
	do
		local lay = Instance.new("UIListLayout", infoCol)
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.VerticalAlignment = Enum.VerticalAlignment.Center
		lay.Padding = UDim.new(0, 2)
	end

	local nameRow = Instance.new("Frame", infoCol)
	nameRow.LayoutOrder = 1
	nameRow.Size = UDim2.new(1, 0, 0, 24)
	nameRow.BackgroundTransparency = 1

	local displayLbl = Instance.new("TextLabel", nameRow)
	displayLbl.Size = UDim2.fromScale(1, 1)
	displayLbl.BackgroundTransparency = 1
	displayLbl.Font = Enum.Font.GothamBold
	displayLbl.TextSize = 20
	displayLbl.TextColor3 = C.text
	displayLbl.Text = data.DisplayName or data.Username
	displayLbl.TextXAlignment = Enum.TextXAlignment.Left
	displayLbl.TextTruncate = Enum.TextTruncate.AtEnd
	themed(displayLbl, "TextColor3", "text")

	local userLbl = Instance.new("TextLabel", infoCol)
	userLbl.LayoutOrder = 2
	userLbl.Size = UDim2.new(1, 0, 0, 15)
	userLbl.BackgroundTransparency = 1
	userLbl.Font = Enum.Font.Gotham
	userLbl.TextSize = 12
	userLbl.TextColor3 = C.subtext
	userLbl.Text = "@" .. (data.Username or "")
	userLbl.TextXAlignment = Enum.TextXAlignment.Left
	userLbl.TextTruncate = Enum.TextTruncate.AtEnd
	themed(userLbl, "TextColor3", "subtext")

	-- Presence indicator dot + text
	local presRow = Instance.new("Frame", infoCol)
	presRow.LayoutOrder = 3
	presRow.Size = UDim2.new(1, 0, 0, 17)
	presRow.BackgroundTransparency = 1
	local presDot = Instance.new("Frame", presRow)
	presDot.Size = UDim2.fromOffset(7, 7)
	presDot.Position = UDim2.new(0, 0, 0.5, -3)
	presDot.BackgroundColor3 = presenceColorFor(data.PresenceType)
	presDot.BorderSizePixel = 0
	Instance.new("UICorner", presDot).CornerRadius = UDim.new(1, 0)
	local presLbl = Instance.new("TextLabel", presRow)
	presLbl.Size = UDim2.new(1, -13, 1, 0)
	presLbl.Position = UDim2.new(0, 13, 0, 0)
	presLbl.BackgroundTransparency = 1
	presLbl.Font = Enum.Font.GothamMedium
	presLbl.TextSize = 12
	presLbl.TextColor3 = presenceColorFor(data.PresenceType)
	presLbl.Text = data.Presence or ""
	presRow.Visible = data.Presence ~= nil
	presLbl.TextXAlignment = Enum.TextXAlignment.Left
	presLbl.TextTruncate = Enum.TextTruncate.AtEnd

	-- Action buttons row under the avatar/info
	local actRow = Instance.new("Frame", heroCard)
	actRow.LayoutOrder = 20
	actRow.Size = UDim2.new(1, 0, 0, 30)
	actRow.BackgroundTransparency = 1
	local actLay = Instance.new("UIListLayout", actRow)
	actLay.FillDirection = Enum.FillDirection.Horizontal
	actLay.Padding = UDim.new(0, 8)
	actLay.SortOrder = Enum.SortOrder.LayoutOrder
	actLay.VerticalAlignment = Enum.VerticalAlignment.Center

	actRow.ClipsDescendants = false
	-- 1 botón: ancho completo
	local viewCharBtn = DS.makeButton(actRow, "Ver avatar", "secondary", {order = 1, size = UDim2.new(1, 0, 0, 30)})
	viewCharBtn.MouseButton1Click:Connect(function()
		showCharacterModal(data.UserId, data.Username)
	end)

	-- addShineHover(viewCharBtn): reemplazado por DS.interact (makeButton); ambos tweeneaban el fondo.

	-- 2 botones: 1 gap de 8px
	if data.PresenceType == 2 and data.PresencePlace and data.PresenceGame then
		viewCharBtn.Size = UDim2.new(0.5, -4, 0, 30)
		local joinBtn = DS.makeButton(actRow, "Unirse", "secondary", {order = 3, size = UDim2.new(0.5, -4, 0, 30)})
		joinBtn.MouseButton1Click:Connect(function()
			statusLabel.Text = "Intentando unirse..."
			local TS = game:GetService("TeleportService")
			local ok = pcall(function()
				TS:TeleportToPlaceInstance(data.PresencePlace, data.PresenceGame, player)
			end)
			if not ok then
				statusLabel.Text = "No disponible (servidor lleno, privado o sin acceso)."
			end
		end)
	end

	-- Etiqueta NX: píldora pequeña a la derecha del nombre, mismo estilo que el head tag
	local nxChip = Instance.new("TextLabel", nameRow)
	nxChip.Name = "NXTag"
	nxChip.AnchorPoint = Vector2.new(0, 0.5)
	nxChip.Size = UDim2.fromOffset(0, 18)
	nxChip.TextTruncate = Enum.TextTruncate.AtEnd   -- el ancho lo pone encajar()
	nxChip.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	nxChip.BorderSizePixel = 0
	nxChip.Font = Enum.Font.GothamBlack
	nxChip.TextSize = 10
	nxChip.TextColor3 = Color3.fromRGB(255, 255, 255)
	nxChip.Text = ""
	nxChip.Visible = false
	Instance.new("UICorner", nxChip).CornerRadius = UDim.new(1, 0)
	do
		local st = Instance.new("UIStroke", nxChip)
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border  -- en un texto, sin esto bordea las letras
		st.Color = Color3.fromRGB(255, 255, 255)
		st.Transparency = 0.5
		local pad = Instance.new("UIPadding", nxChip)
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	end

	-- Reparte el ancho: si no caben, se quitan los datos de la derecha; un nombre
	-- largo se corta y la etiqueta sigue entera a su lado.
	local function encajar()
		local total = heroInner.AbsoluteSize.X
		local conDatos = nDatos > 0 and (total <= 0 or total >= 380)
		statsCol.Visible = conDatos
		infoCol.Size = UDim2.new(1, -112 - (conDatos and STATS_W + 12 or 0), 1, 0)
		if total <= 0 then return end
		local libre = total - 112 - (conDatos and STATS_W + 12 or 0)
		local function ancho(lbl)
			return game:GetService("TextService"):GetTextSize(lbl.Text, lbl.TextSize, lbl.Font, Vector2.new(1e4, 1e4)).X
		end
		local ok, medida = pcall(ancho, displayLbl)
		-- Un rol muy largo se corta para dejar sitio al nombre (90 px como mucho).
		local chip = 0
		if nxChip.Visible then
			local okC, c = pcall(ancho, nxChip)
			local cabe = libre - 10 - math.min(ok and medida + 2 or 90, 90)
			c = math.max(40, math.min((okC and c or 80) + 18, cabe))
			nxChip.Size = UDim2.fromOffset(c, 18)
			chip = c + 10
		end
		local w = math.max(20, math.min(ok and medida + 2 or libre, libre - chip))
		displayLbl.Size = UDim2.new(0, w, 1, 0)
		nxChip.Position = UDim2.new(0, w + 9, 0.5, 0)
	end
	encajar()
	heroInner:GetPropertyChangedSignal("AbsoluteSize"):Connect(encajar)

	do
		local renderedFor = data.UserId
		local function applyTag(t)
			if not t or not nxChip.Parent then return end
			if currentData == nil or currentData.UserId ~= renderedFor then return end

			-- Solo el rol ("NX OWNER", "NX USERS"...): sin icono, sin usuario.
			nxChip.Text = _G.NXTagKit.titulo(t.tag)
			nxChip.Visible = true
			encajar()
		end
		local now = getNXTag(data.UserId)
		if now then
			applyTag(now)
		else
			local function reintentar()
				if currentData == nil or currentData.UserId ~= renderedFor then return end
				if not nxChip.Parent then return end
				applyTag(getNXTag(renderedFor))
			end
			_G.NXTagKit.alCargarLegacy(reintentar)
			if _G.NXV2 and _G.NXV2.onReady then _G.NXV2.onReady(reintentar) end
		end
	end

	-- Helper: agrega botón "Copiar" a una DataRow
	local function addCopyButton(row, textToCopy)
		row.Size = UDim2.new(1, 0, 0, 28)
		for _, ch in ipairs(row:GetChildren()) do
			if ch:IsA("TextLabel") and ch.TextXAlignment == Enum.TextXAlignment.Right then
				ch.Size = UDim2.new(1, -86, 1, 0); break
			end
		end
		local btn = Instance.new("TextButton", row)
		btn.LayoutOrder = 99
		btn.Size = UDim2.new(0, 72, 0, 22)
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.Position = UDim2.new(1, -2, 0.5, 0)
		btn.BackgroundColor3 = C.surface
		btn.Text = "Copiar"
		btn.Font = Enum.Font.GothamMedium
		btn.TextSize = DS.text.sm
		btn.TextColor3 = C.text
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.ZIndex = 3
		themed(btn, "BackgroundColor3", "surface")
		themed(btn, "TextColor3", "text")
		Instance.new("UICorner", btn).CornerRadius = DS.corner.sm
		local st = Instance.new("UIStroke", btn)
		st.Color = C.border; st.Thickness = 1
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		themed(st, "Color", "border")
		btn.MouseButton1Click:Connect(function()
			local ok = clipboard(tostring(textToCopy or ""))
			btn.Text = ok and "✓ Copiado" or "✗ Sin portapapeles"
			task.delay(1.1, function()
				if btn and btn.Parent then btn.Text = "Copiar" end
			end)
		end)
		return btn
	end

	-- Identity card (grid layout)
	-- NO usar animateCardIn aquí: idCard tiene su propio cellStagger por fila
	-- que ya anima cada celda individualmente. Doble animación causa conflicto
	-- de tweens y delay visual.
	local idCard = DS.makeCard(profileScroll, {order = 1, title = "Identidad"})
	if ANIM.enabled and not skipEntrance then
		local glassT = (THEMES[store.theme] and THEMES[store.theme]._glow) and 0.3 or 0
		idCard.BackgroundTransparency = 1
		task.defer(function()
			if not idCard.Parent then return end
			local fadeInfo = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
			motionTween(idCard, fadeInfo, { BackgroundTransparency = glassT })
		end)
	end

	-- Identity rows container (card con glow, vertical, full-width)
	local idGrid = Instance.new("Frame", idCard)
	idGrid.LayoutOrder = 2; idGrid.Size = UDim2.new(1, 0, 0, 0)
	idGrid.BackgroundColor3 = C.card; idGrid.BorderSizePixel = 0
	Instance.new("UICorner", idGrid).CornerRadius = DS.corner.md
	themed(idGrid, "BackgroundColor3", "card")
	if THEMES[store.theme] and THEMES[store.theme]._glow then
		idGrid.BackgroundTransparency = 0.22
	else
		idGrid.BackgroundTransparency = 0
	end
	do
		local gst = Instance.new("UIStroke", idGrid)
		gst.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		gst.Transparency = 0.6
		themed(gst, "Color", "border")
	end
	do
		local lay = Instance.new("UIListLayout", idGrid)
		lay.FillDirection = Enum.FillDirection.Vertical
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.Padding = UDim.new(0, 0)
	end

	-- Helper: one row in the identity list (do..end to avoid root locals)
	do
		local NXI = _G.NXIcons or {}
		local COPY_ICON = NXI.copy or ""
		local cellStagger = 0
		local cellCount = 0
		local function makeInfoCell(icon, label, value, order, copyValue, valueRole, iconKey)
			local hasIcon = (icon ~= "")
			local ROW_H = 50

			local cell = Instance.new("Frame", idGrid)
			cell.LayoutOrder = order
			cell.Size = UDim2.new(1, 0, 0, ROW_H)
			cell.BorderSizePixel = 0
			cell.ClipsDescendants = true

			cellCount = cellCount + 1
			cell.BackgroundColor3 = C.card
			cell.BackgroundTransparency = 1

			local cp = Instance.new("UIPadding", cell)
			cp.PaddingLeft = UDim.new(0, DS.pad.card); cp.PaddingRight = UDim.new(0, DS.pad.card)

			local textStart = 0
			if hasIcon then
				local icoImg = Instance.new("ImageLabel", cell)
				icoImg.Size = UDim2.fromOffset(28, 28)
				icoImg.AnchorPoint = Vector2.new(0, 0.5)
				icoImg.Position = UDim2.new(0, 0, 0.5, 0)
				icoImg.BackgroundTransparency = 1
				icoImg.Image = icon
				icoImg.ImageColor3 = C.accent
				icoImg.ScaleType = Enum.ScaleType.Fit
				icoImg.ResampleMode = Enum.ResamplerMode.Default
				themed(icoImg, "ImageColor3", "accent")
				textStart = 40
			end

			local lbl = Instance.new("TextLabel", cell)
			lbl.Size = UDim2.new(0.4, -textStart, 1, 0)
			lbl.Position = UDim2.new(0, textStart, 0, 0)
			lbl.BackgroundTransparency = 1
			lbl.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)
			lbl.TextSize = DS.text.md
			lbl.TextColor3 = C.subtext; lbl.Text = label
			lbl.TextXAlignment = Enum.TextXAlignment.Left
			lbl.TextYAlignment = Enum.TextYAlignment.Center
			lbl.TextTruncate = Enum.TextTruncate.AtEnd
			themed(lbl, "TextColor3", "subtext")

			local rOff = copyValue and -36 or 0
			local val = Instance.new("TextLabel", cell)
			val.Size = UDim2.new(0.6, rOff, 1, 0)
			val.Position = UDim2.new(0.4, 0, 0, 0)
			val.BackgroundTransparency = 1
			val.FontFace = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.SemiBold)
			val.TextSize = DS.text.md + 1
			val.TextColor3 = valueRole and C[valueRole] or C.text
			val.Text = tostring(value or "\226\128\148")
			val.TextXAlignment = Enum.TextXAlignment.Right
			val.TextYAlignment = Enum.TextYAlignment.Center
			val.TextTruncate = Enum.TextTruncate.AtEnd
			themed(val, "TextColor3", valueRole or "text")

			if copyValue then
				local btn = Instance.new("TextButton", cell)
				btn.Size = UDim2.fromOffset(28, 28)
				btn.AnchorPoint = Vector2.new(1, 0.5); btn.Position = UDim2.new(1, 0, 0.5, 0)
				btn.BackgroundColor3 = C.surface; btn.BackgroundTransparency = 0.5
				btn.BorderSizePixel = 0
				btn.Text = ""; btn.AutoButtonColor = false; btn.ZIndex = 3
				Instance.new("UICorner", btn).CornerRadius = DS.corner.sm
				themed(btn, "BackgroundColor3", "surface")
				if COPY_ICON ~= "" then
					local cpIco = Instance.new("ImageLabel", btn)
					cpIco.Size = UDim2.fromOffset(16, 16)
					cpIco.AnchorPoint = Vector2.new(0.5, 0.5)
					cpIco.Position = UDim2.new(0.5, 0, 0.5, 0)
					cpIco.BackgroundTransparency = 1
					cpIco.Image = COPY_ICON
					cpIco.ImageColor3 = C.subtext
					cpIco.ScaleType = Enum.ScaleType.Fit
					themed(cpIco, "ImageColor3", "subtext")
					btn.MouseEnter:Connect(function() cpIco.ImageColor3 = C.text end)
					btn.MouseLeave:Connect(function() cpIco.ImageColor3 = C.subtext end)
					btn.MouseButton1Click:Connect(function()
						local ok = clipboard(tostring(copyValue))
						cpIco.ImageColor3 = ok and C.good or C.bad
						if _G.NXToast then
							_G.NXToast(iconKey or "copy", "Copiado: " .. label)
						end
						task.delay(1.2, function()
							if cpIco and cpIco.Parent then cpIco.ImageColor3 = C.subtext end
						end)
					end)
				else
					btn.Text = "\226\142\152"; btn.Font = Enum.Font.GothamMedium; btn.TextSize = DS.text.sm
					btn.TextColor3 = C.subtext
					themed(btn, "TextColor3", "subtext")
					btn.MouseButton1Click:Connect(function()
						local ok = clipboard(tostring(copyValue))
						btn.TextColor3 = ok and C.good or C.bad
						btn.Text = ok and "\226\156\147" or "\226\156\151"
						if _G.NXToast then
							_G.NXToast(iconKey or "copy", "Copiado: " .. label)
						end
						task.delay(1.2, function()
							if btn and btn.Parent then btn.Text = "\226\142\152"; btn.TextColor3 = C.subtext end
						end)
					end)
				end
			end

			local div = Instance.new("Frame", cell)
			div.Size = UDim2.new(1, -24, 0, 1)
			div.AnchorPoint = Vector2.new(0.5, 1)
			div.Position = UDim2.new(0.5, 0, 1, 0)
			div.BackgroundColor3 = C.divider; div.BackgroundTransparency = 0.5
			div.BorderSizePixel = 0
			themed(div, "BackgroundColor3", "divider")

			if ANIM.enabled and not skipEntrance then
				local delay = cellStagger * 0.02
				cellStagger = cellStagger + 1
				div.BackgroundTransparency = 1
				task.delay(delay, function()
					if not cell.Parent then return end
					local info = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
					TweenService:Create(div, info, { BackgroundTransparency = 0.5 }):Play()
				end)
			end

			return cell
		end

		-- Nombre y usuario se repiten aquí a propósito: es donde se copian.
		-- El enlace va en Huella y el grupo principal, en Estadísticas.
		makeInfoCell(NXI.displayname or "", "Display Name",    data.DisplayName,                 1, data.DisplayName, nil, "displayname")
		makeInfoCell(NXI.username    or "", "Username",        data.Username,                    2, data.Username, nil, "username")
		makeInfoCell(NXI.userid      or "", "UserId",          tostring(data.UserId),            3, data.UserId, nil, "userid")
		-- Lo que no se pudo obtener no se dibuja: ni guiones ni avisos.
		local function hay(v) return v ~= nil and not tostring(v):find("^No disponible") and not tostring(v):find("^No verificable") end
		if hay(data.Subscription) then
			makeInfoCell(NXI.suscripcion or "", "Suscripción", data.Subscription, 4)
		end
		do
			-- Estado único: baneo (users) + borrado (user-profile-api).
			local est, rol = "Sin baneo conocido", "warn"
			if data.Banned == "Sí" then est, rol = "Baneada", "bad"
			elseif data.IsDeleted == true then est, rol = "Borrada", "bad"
			elseif data.IsDeleted == false then est, rol = "Activa", "good" end
			if hay(data.Banned) or rol ~= "warn" then makeInfoCell(NXI.ban or "", "Estado", est, 5, nil, rol) end
			local ver, vrol = data.Verified or "No", nil
			if data.VerifiedApi ~= nil and data.VerifiedApi ~= (data.Verified == "Sí") then
				ver, vrol = "Las fuentes no coinciden", "warn"
			elseif data.Verified == "Sí" then vrol = "good" end
			if hay(ver) then makeInfoCell(NXI.shield or "", "Verificada", ver, 6, nil, vrol) end
		end
		if data.CountryEmoji and data.CountryName then
			makeInfoCell("", "País", data.CountryEmoji .. "  " .. data.CountryName, 7, nil, nil, nil)
		end
		if hay(data.Created) then makeInfoCell(NXI.creacion or "", "Creación", data.Created, 8) end
		if hay(data.AccountAge) then makeInfoCell(NXI.edad or "", "Edad de cuenta", data.AccountAge, 9) end
		-- Ocultar divider de la última fila
		local lastCell = nil
		for _, ch in ipairs(idGrid:GetChildren()) do
			if ch:IsA("Frame") and ch.LayoutOrder and (not lastCell or ch.LayoutOrder > lastCell.LayoutOrder) then
				lastCell = ch
			end
		end
		if lastCell then
			for _, ch in ipairs(lastCell:GetChildren()) do
				if ch:IsA("Frame") and ch.Size.Y.Offset == 1 then
					ch:Destroy()
					break
				end
			end
		end

		-- Altura explícita: evita nested AutomaticSize (causa de card colapsada)
		idGrid.Size = UDim2.new(1, 0, 0, cellCount * 50)
		-- FIX: idCard (AutomaticSize Y + ClipsDescendants) calculaba su alto ANTES
		-- de que idGrid tuviera tamaño, y Roblox no re-mide hasta otro cambio de
		-- layout (p. ej. hacer scroll): solo se veía el fondo y el grid quedaba
		-- recortado. Se fuerza el re-cálculo en el siguiente frame.
		task.defer(function()
			if not idCard.Parent then return end
			idCard.AutomaticSize = Enum.AutomaticSize.None
			idCard.AutomaticSize = Enum.AutomaticSize.Y
			local sc = idCard.Parent
			if sc:IsA("ScrollingFrame") then
				local cp = sc.CanvasPosition
				sc.CanvasPosition = cp + Vector2.new(0, 1)
				sc.CanvasPosition = cp
			end
		end)
	end

	-- Description card
	if not data.DescHidden then   -- Roblox ya no la envía: sin dato no hay tarjeta
		local descCard = addDescription(profileScroll, data.Description)
		descCard.LayoutOrder = 2
		animateCardIn(descCard, 0.12)
	end


	-- ---------- PESTAÑA ESTADÍSTICAS ----------
	-- addFriendsDropdown(statsScroll, data, 5) -- desactivado: lista requiere auth que el executor no soporta
	-- Arriba, las tres cifras principales en grande; debajo, el resto en filas con icono.
	-- Lo que no se pudo obtener no se dibuja.
	do
		local function texto(parent, size, font, role, txt)
			local t = Instance.new("TextLabel", parent)
			t.BackgroundTransparency = 1
			t.Font = font
			t.TextSize = size
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.TextTruncate = Enum.TextTruncate.AtEnd
			t.Text = txt
			themed(t, "TextColor3", role)
			return t
		end
		local function linea(parent, size, pos)
			local l = Instance.new("Frame", parent)
			l.Name = "Linea"
			l.BorderSizePixel = 0
			l.BackgroundTransparency = 0.4
			l.Size, l.Position = size, pos
			themed(l, "BackgroundColor3", "divider")
			return l
		end
		local function quitarNil(lista)                   -- { etiqueta, valor, ... } solo con valor
			local r = {}
			for i = 1, lista.n do
				if lista[i][2] ~= nil then r[#r + 1] = lista[i] end
			end
			return r
		end

		-- Cifras principales
		local cifras = quitarNil({ n = 3, { "Amigos", data.Friends }, { "Seguidores", data.Followers }, { "Siguiendo", data.Following } })
		if #cifras > 0 then
			local card = DS.makeCard(statsScroll, { order = 0 })
			local fila = Instance.new("Frame", card)
			fila.Size = UDim2.new(1, 0, 0, 42)
			fila.BackgroundTransparency = 1
			for i, c in ipairs(cifras) do
				local x = (i - 1) / #cifras
				local sangria = i > 1 and 14 or 0
				if i > 1 then linea(fila, UDim2.new(0, 1, 1, 0), UDim2.fromScale(x, 0)) end
				local et = texto(fila, 12, Enum.Font.Gotham, "subtext", c[1])
				et.Position = UDim2.new(x, sangria, 0, 0)
				et.Size = UDim2.new(1 / #cifras, -sangria - 8, 0, 16)
				local val = texto(fila, 20, Enum.Font.GothamBold, "text", tostring(c[2]))
				val.Position = UDim2.new(x, sangria, 0, 18)
				val.Size = UDim2.new(1 / #cifras, -sangria - 8, 0, 24)
			end
			animateCardIn(card, 0.0)
		end

		-- Resto de datos
		local grupo = type(data.PrimaryGroup) == "table" and type(data.PrimaryGroup.group) == "table"
			and data.PrimaryGroup.group.name or nil
		local filas = quitarNil({ n = 5,
			{ "Grupos", data.Groups, "10747373426" },
			{ "Grupo principal", grupo, "10734951847" },
			{ "Insignias", data.Badges, "10709769406" },
			{ "Favoritos", data.Favorites, "10734966248" },
			{ "Experiencias creadas", data.CreatedGames, "10709782497" },
		})
		if #filas > 0 then
			local ALTO = 34
			local card = DS.makeCard(statsScroll, { order = 1 })
			local pad = card:FindFirstChildOfClass("UIPadding")
			pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 3), UDim.new(0, 3)
			local caja = Instance.new("Frame", card)
			caja.Size = UDim2.new(1, 0, 0, ALTO * #filas)
			caja.BackgroundTransparency = 1
			for i, f in ipairs(filas) do
				local fila = Instance.new("Frame", caja)
				fila.Position = UDim2.fromOffset(0, (i - 1) * ALTO)
				fila.Size = UDim2.new(1, 0, 0, ALTO)
				fila.BackgroundTransparency = 1
				local ico = Instance.new("ImageLabel", fila)
				ico.AnchorPoint = Vector2.new(0, 0.5)
				ico.Position = UDim2.fromScale(0, 0.5)
				ico.Size = UDim2.fromOffset(17, 17)
				ico.BackgroundTransparency = 1
				ico.ScaleType = Enum.ScaleType.Fit
				ico.Image = "rbxassetid://" .. f[3]
				themed(ico, "ImageColor3", "accent")
				local et = texto(fila, 13, Enum.Font.Gotham, "subtext", f[1])
				et.Position = UDim2.fromOffset(28, 0)
				et.Size = UDim2.new(0.45, -28, 1, 0)
				local val = texto(fila, 13, Enum.Font.GothamBold, "text", tostring(f[2]))
				val.TextXAlignment = Enum.TextXAlignment.Right
				val.Position = UDim2.fromScale(0.45, 0)
				val.Size = UDim2.fromScale(0.55, 1)
				if i < #filas then linea(fila, UDim2.new(1, 0, 0, 1), UDim2.new(0, 0, 1, -1)) end
			end
			animateCardIn(card, 0.05)
		end
	end

	local exportFrame = Instance.new("Frame", statsScroll)
	exportFrame.LayoutOrder = 50
	exportFrame.Size = UDim2.new(1, 0, 0, 32)
	exportFrame.BackgroundTransparency = 1
	local exportLay = Instance.new("UIListLayout", exportFrame)
	exportLay.FillDirection = Enum.FillDirection.Horizontal
	exportLay.Padding = UDim.new(0, 8)
	exportLay.SortOrder = Enum.SortOrder.LayoutOrder

	local function mkBtn(text, ord)
		return DS.makeButton(exportFrame, text, "secondary", {order = ord})
	end

	local order = {
		{"Username","Username"},{"Display Name","DisplayName"},{"UserId","UserId"},{"Link","ProfileUrl"},
		{"Suscripción","Subscription"},{"Estado","Presence"},{"Verificado","Verified"},{"Baneado","Banned"},
		{"País","CountryName"},
		{"Creación","Created"},{"Edad de cuenta","AccountAge"},{"Descripción","Description"},
		{"Amigos","Friends"},{"Seguidores","Followers"},{"Siguiendo","Following"},
		{"Grupos","Groups"},{"Badges","Badges"},{"Favoritos","Favorites"},
		{"Experiencias creadas","CreatedGames"},
	}

	-- Construye las líneas de texto del informe (incluye historial de nombres).
	local function buildTxtLines()
		local lines = {}
		for _, pair in ipairs(order) do
			local v = data[pair[2]]
			if v ~= nil and not tostring(v):find("^No disponible") and not tostring(v):find("^No verificable") then
				table.insert(lines, pair[1] .. ": " .. tostring(v))
			end
		end
		-- Nombres anteriores: si la API falló, la línea no sale.
		if type(data._namesCached) == "table" and #data._namesCached > 0 then
			local extra = data._namesHasMore and " (y más)" or ""
			lines[#lines+1] = "Nombres anteriores: " .. table.concat(data._namesCached, ", ") .. extra
		elseif data._namesCached then
			lines[#lines+1] = "Nombres anteriores: ninguno visible (puede estar oculto)"
		end
		return lines
	end

	-- Copia "limpia" de data para exportar: sin los campos de caché internos
	-- (prefijo "_") y con los nombres anteriores ya incluidos.
	local function buildExportData()
		local out = {}
		for k, v in pairs(data) do
			local vacio = type(v) == "string" and (v:find("^No disponible") or v:find("^No verificable"))
			if not vacio and (type(k) ~= "string" or k:sub(1, 1) ~= "_") then
				out[k] = v
			end
		end
		out.NombresAnteriores = (type(data._namesCached) == "table") and data._namesCached or nil
		return out
	end

	-- Asegura que el historial de nombres esté en caché antes de exportar.
	-- Si aún no se pidió (p. ej. no abriste la pestaña Perfil), lo pide bajo
	-- demanda y ejecuta "after" al terminar. Reusa la caché si ya existe.
	local function withNames(prepMsg, after)
		if data._namesCached ~= nil then
			after()
			return
		end
		statusLabel.Text = prepMsg
		local wantFor = data.UserId
		task.spawn(function()
			if searchGen ~= renderGen then return end
			-- Canal compartido: si los nombres ya vienen en camino, espera esa petición.
			_G.NXPlus.nombres(data, function()
				if searchGen ~= renderGen then return end
				if currentData and currentData.UserId ~= wantFor then return end
				after()
			end)
		end)
	end

	-- Feedback visual EN EL PROPIO BOTÓN: cambia a "✓" un instante, desactiva, y vuelve.
	local _flashGen = {}
	local function flashBtn(btn, msg)
		local orig = btn:GetAttribute("_flashOrig") or btn.Text
		btn:SetAttribute("_flashOrig", orig)
		_flashGen[btn] = (_flashGen[btn] or 0) + 1
		local myGen = _flashGen[btn]
		btn.Text = msg
		btn.Active = false
		btn.AutoButtonColor = false
		task.delay(1.5, function()
			if btn and btn.Parent and _flashGen[btn] == myGen then
				btn.Text = orig
				btn.Active = true
				btn.AutoButtonColor = true
				btn:SetAttribute("_flashOrig", nil)
				_flashGen[btn] = nil
			end
		end)
	end

	local txtBtn = mkBtn("Copiar TXT", 1)
	txtBtn.MouseButton1Click:Connect(function()
		withNames("Preparando TXT (historial de nombres)...", function()
			local ok = pcall(function() clipboard(table.concat(buildTxtLines(), "\n")) end)
			if ok then
				flashBtn(txtBtn, "Copiado ✓")
				if _G.NXToast then _G.NXToast("copy", "TXT copiado al portapapeles") end
			else
				flashBtn(txtBtn, "Error")
			end
		end)
	end)

	local jsonBtn = mkBtn("Copiar JSON", 2)
	jsonBtn.MouseButton1Click:Connect(function()
		withNames("Preparando JSON (historial de nombres)...", function()
			local ok = pcall(function() clipboard(HttpService:JSONEncode(buildExportData())) end)
			if ok then
				flashBtn(jsonBtn, "Copiado ✓")
				if _G.NXToast then _G.NXToast("copy", "JSON copiado al portapapeles") end
			else
				flashBtn(jsonBtn, "Error")
			end
		end)
	end)

	-- ---------- PESTAÑA ITEMS (avatar + precio + grupos + badges + RAP) ----------
	local priceCard = addNoteCard(itemsScroll, "Precio del avatar", "Calculando...")
	priceCard.LayoutOrder = 1

	local itemsCard = addNoteCard(itemsScroll, "Items equipados", "Cargando...")
	itemsCard.LayoutOrder = 2

	local groupsCard = addNoteCard(itemsScroll, "Grupos", "Cargando...")
	groupsCard.LayoutOrder = 3

	local badgesCard = addNoteCard(itemsScroll, "Badges recientes", "Cargando...")
	badgesCard.LayoutOrder = 4

	local rapCard = addNoteCard(itemsScroll, "RAP (valor limiteds)",
		"Consultando limiteds...")
	rapCard.LayoutOrder = 5

	for i, c in ipairs({ priceCard, itemsCard, groupsCard, badgesCard, rapCard }) do
		animateCardIn(c, (i - 1) * 0.05)
	end

	local itemsFor = data.UserId
	task.spawn(function()
		if searchGen ~= renderGen then return end
		local items, total
		if data._itemsCached ~= nil then
			items = data._itemsCached or nil
			total = data._itemsTotalCached
		else
			local ok, lista, suma, faltan = pcall(getWornItems, data.UserId)
			if ok then items, total = lista, suma end
			data._itemsCached = items or false
			data._itemsTotalCached = total
			data._itemsFaltan = ok and items and (faltan or 0) or 0
		end
		if currentData == nil or currentData.UserId ~= itemsFor then return end
		if not itemsCard.Parent then return end
		if not items then
			itemsCard.Visible, priceCard.Visible = false, false   -- sin dato no hay tarjeta
			return
		end
		if #items == 0 then
			poner(itemsCard, "No lleva items equipados.")
			poner(priceCard, "0 R$ (sin items con precio).")
			return
		end
		local faltan = data._itemsFaltan or 0
		if total and faltan > 0 then
			poner(priceCard, "Al menos " .. tostring(total) .. " R$\n(Suma de "
				.. (#items - faltan) .. " de " .. #items .. " items.)")
		elseif total then
			poner(priceCard, "≈ " .. tostring(total) .. " R$ en total\n"
				.. "(Suma del precio de catálogo de lo equipado. Aproximado: "
				.. "los items gratis o sin precio cuentan como 0.)")
		else
			priceCard.Visible = false
		end
		local names = {}
		for _, it in ipairs(items) do
			local priceTxt = (it.price and it.price > 0) and (" — " .. it.price .. " R$") or ""
			table.insert(names, "• " .. (it.name or ("Asset " .. it.id)) .. priceTxt)
		end
		_G.NXCrece(itemsCard, function()
		local b = bodyOf(itemsCard)
		if b then b.Text = #items .. " item(s):\n" .. table.concat(names, "\n") end
		local grid = Instance.new("Frame", itemsCard)
		grid.LayoutOrder = 2
		grid.Size = UDim2.new(1, 0, 0, 0)
		grid.AutomaticSize = Enum.AutomaticSize.Y
		grid.BackgroundTransparency = 1
		local gl = Instance.new("UIGridLayout", grid)
		gl.CellSize = UDim2.new(0, 56, 0, 56)
		gl.CellPadding = UDim2.new(0, 6, 0, 6)
		for _, it in ipairs(items) do
			local thumb = Instance.new("ImageLabel", grid)
			thumb.Size = UDim2.new(0, 56, 0, 56)
			thumb.BackgroundColor3 = C.surface
			thumb.BorderSizePixel = 0
			thumb.Image = ("rbxthumb://type=Asset&id=%d&w=150&h=150"):format(it.id)
			Instance.new("UICorner", thumb).CornerRadius = UDim.new(0, 6)
		end
		end)
	end)

	task.spawn(function()
		if searchGen ~= renderGen then return end
		local groups
		if data._groupsCached ~= nil then
			groups = data._groupsCached or nil
		else
			local ok, lista = pcall(getGroupsDetailed, data.UserId)
			groups = ok and lista or nil
			data._groupsCached = groups or false
		end
		if currentData == nil or currentData.UserId ~= itemsFor then return end
		if not groupsCard.Parent then return end
		local function escribir(txt) poner(groupsCard, txt) end
		if not groups then groupsCard.Visible = false; return end
		-- Con Data Validation ON se descartan las entradas mal formadas (sin
		-- nombre o sin rol) en vez de pintarlas como "?  —  ?".
		local descartados = 0
		if Shield.flags.data then
			groups, descartados = Shield.valid.list(groups, Shield.shape.group)
		end
		if #groups == 0 then
			escribir((descartados > 0)
				and ("Sin grupos válidos (" .. descartados .. " entrada(s) descartada(s) por datos corruptos).")
				or  "No está en ningún grupo.")
			return
		end
		local lines = {}
		for _, g in ipairs(groups) do
			table.insert(lines, "• " .. g.name .. "  —  " .. g.role)
		end
		escribir(table.concat(lines, "\n")
			.. ((descartados > 0) and ("\n" .. descartados .. " entrada(s) descartada(s) por NX Shields.") or ""))
	end)

	task.spawn(function()
		if searchGen ~= renderGen then return end
		local badges
		if data._badgesCached ~= nil then
			badges = data._badgesCached or nil
		else
			local ok, lista = nil, nil
			if not data._badgesSinPermiso then ok, lista = pcall(getRecentBadges, data.UserId, 12) end
			badges = ok and lista or nil
			data._badgesCached = badges or false
		end
		if currentData == nil or currentData.UserId ~= itemsFor then return end
		if not badgesCard.Parent then return end
		local function escribir(txt) poner(badgesCard, txt) end
		if not badges then
			badgesCard.Visible = false
			return
		end
		local descartados = 0
		if Shield.flags.data then
			badges, descartados = Shield.valid.list(badges, Shield.shape.badge)
		end
		if #badges == 0 then
			escribir((descartados > 0)
				and ("Sin badges válidos (" .. descartados .. " descartado(s) por datos corruptos).")
				or  "Sin badges recientes.")
			return
		end
		local lines = {}
		for _, bd in ipairs(badges) do table.insert(lines, "• " .. bd.name) end
		escribir("Últimos " .. #badges .. ":\n" .. table.concat(lines, "\n")
			.. ((descartados > 0) and ("\n" .. descartados .. " descartado(s) por NX Shields.") or ""))
	end)

	-- RAP COMPARTIDO. Antes, la tarjeta de RAP y el recálculo de Influencia
	-- lanzaban getRAP() a la vez con _rapCached todavía en nil: DOS peticiones
	-- simultáneas a Rolimon's por cada render (y el render se repite en cada
	-- cambio de tema). Ahora la primera llamada crea la petición y la segunda
	-- se cuelga de la misma, esperando su resultado.
	local function withRAP(cb)
		if data._rapCached ~= nil then
			cb(data._rapCached or nil)
			return
		end
		data._rapWaiters = data._rapWaiters or {}
		table.insert(data._rapWaiters, cb)
		if data._rapInflight then return end       -- ya hay una petición en curso
		data._rapInflight = true
		-- Termina SIEMPRE y avisa a todos, aunque ya se esté viendo otro perfil
		-- (cada callback comprueba si su tarjeta sigue viva). Antes se salía sin
		-- avisar y la tarjeta quedaba en "Consultando..." al volver de la caché.
		task.spawn(function()
			local okR, rap, motivo = pcall(getRAP, data.UserId)
			if not okR then rap, motivo = nil, "sin_respuesta" end
			data._rapMotivo = motivo
			data._rapFuente = rap and rap.fuente or nil
			data._rapParcial = rap and rap.parcial or nil
			local val = rap and tonumber(rap.rap) or nil
			if Shield.flags.data and val ~= nil and (val < 0 or val ~= math.floor(val)) then
				val = nil
			end
			data._rapCached  = val or false
			data._rapInflight = false
			local waiters = data._rapWaiters or {}
			data._rapWaiters = nil
			for _, fn in ipairs(waiters) do pcall(fn, val) end
		end)
	end

	withRAP(function(rapVal)
		if currentData == nil or currentData.UserId ~= itemsFor then return end
		local function escribir(txt) poner(rapCard, txt) end
		if not rapVal or rapVal <= 0 then
			-- 0 confirmado se dice; sin dato no hay tarjeta.
			if rapVal == 0 then escribir("0 R$ · no tiene limiteds.") else rapCard.Visible = false end
			return
		end
		escribir((data._rapParcial and "RAP estimado: al menos " or "RAP estimado: ") .. tostring(rapVal) .. " R$\n"
			.. (data._rapFuente == "Roblox" and "(Suma del precio medio de sus limiteds, inventario de Roblox.)"
				or "(Fuente: Rolimon's, valor aproximado, NO oficial.)"))
	end)

	-- ---------- PESTAÑA ANÁLISIS ----------
	-- Orden: puntuaciones (1), sus detalles (2 y 3), amigos en común (4), historial de
	-- usernames (5) e integridad (7).
	-- TARJETA DE INTEGRIDAD (NX Shields). Va al final de la pestaña (LayoutOrder 7)
	-- y dice, con el resultado real de las comprobaciones, de qué puede fiarse el usuario.
	do
		local st = data._state or "verified"
		local ETIQ = {
			verified   = { "Datos verificados",     "good", "Todas las respuestas pasaron la validación." },
			partial    = { "Datos parciales",       "warn", "Algunas consultas no respondieron. Lo que falta no se muestra." },
			incomplete = { "Datos incompletos",     "warn", "Faltan campos clave del perfil." },
			error      = { "Datos no verificables", "bad",  "Parte de la respuesta no pasó la validación y no se muestra." },
		}
		local e = ETIQ[st] or ETIQ.verified
		-- Con Validación de datos OFF, S.check marca todo "ok" sin validar:
		-- decir "Datos verificados" sería falso. Se etiqueta como lo que es.
		if not Shield.flags.data or not Shield.flags.api then
			st = "unverified"
			e = { "Datos sin verificar", "warn", "Hay protecciones de NX Shields desactivadas: los datos se muestran tal como llegaron, sin validar." }
		end
		-- Diagnóstico: solo en modo avanzado. En normal lo que falta no se enseña.
		if Shield.adv() then
			local cuerpo = e[3]
			do
				local probs = Shield.problemas(data)
				if #probs > 0 then
					cuerpo = cuerpo .. "\n\nDetalle:\n• " .. table.concat(probs, "\n• ")
				end
				if data._timedOut then
					cuerpo = cuerpo .. "\n\nAlguna consulta superó el tiempo límite de 15 s."
				end
				if not Shield.flags.api or not Shield.flags.data then
					local off = {}
					if not Shield.flags.api  then off[#off + 1] = "Verificación API" end
					if not Shield.flags.data then off[#off + 1] = "Validación de datos" end
					cuerpo = cuerpo .. "\n\nProtección desactivada: " .. table.concat(off, " · ")
						.. ". Los datos se muestran sin capa de verificación."
				end
			end
			local integ = addNoteCard(analysisScroll, e[1], cuerpo)
			integ.LayoutOrder = 7
			animateCardIn(integ, 0.25)
		end
	end

	-- ---------- USERNAME INTELLIGENCE (historial + cambios entre snapshots) ----------
	if _G.NXIntel then
		-- [GUARDA] Un error de render no debe dejar la tarjeta vacía en silencio: se avisa en consola.
		local okIntel, errIntel = pcall(_G.NXIntel.buildCard, analysisScroll, data, 5)
		if not okIntel then warn("[NXIntel] buildCard falló: " .. tostring(errIntel))
		elseif errIntel then animateCardIn(errIntel, 0.20) end   -- sin error, es la tarjeta
	end

	-- ¿Hay base suficiente para puntuar? Si faltan 2+ pilares (amigos, badges,
	-- grupos, juegos), las heurísticas leerían nil como 0 y devolverían un
	-- "Riesgo ALT alto" INVENTADO sobre una cuenta normal cuya API falló.
	local fiable, faltantes = Shield.scoresFiables(data)
	if not fiable then
		addNoteCard(analysisScroll,
			"Puntuaciones",
			Shield.adv() and ("Faltan datos clave:\n• " .. table.concat(faltantes, "\n• "))
				or "Vuelve a analizar en un momento para calcularlas.").LayoutOrder = 1
		return
	end

	local trustScore, trustLvl, trustColor, trustReasons = computeTrust(data)
	local altScore,   altLvl,   altColor,   altSignals, altBreakdown = computeAltRisk(data)
	local actScore,   actLvl,   actColor                 = computeActivity(data)
	local inflScore,  inflLvl,  inflColor                = computeInfluence(data, nil)

	local advCard = DS.makeCard(analysisScroll, {order = 1, title = "Puntuaciones"})
	animateCardIn(advCard, 0)

	local _, trustFill = addScoreBar(advCard, "Confianza", trustScore, trustLvl, trustColor, 1)
	local _, actFill = addScoreBar(advCard, "Actividad", actScore, actLvl, actColor, 2)
	local _, inflFill, inflVal = addScoreBar(advCard, "Influencia", inflScore, inflLvl, inflColor, 3)
	local _, altFill = addScoreBar(advCard, "Riesgo ALT", altScore, altLvl, altColor, 4)
	-- Las barras se llenan al ABRIR la pestaña (antes lo hacían ocultas).
	local inflActual = inflScore
	if not analysisScroll.Parent.Visible then
		alAbrir(advCard, function()
			for _, b in ipairs({ { trustFill, trustScore }, { actFill, actScore },
				{ inflFill, inflActual }, { altFill, altScore } }) do
				if b[1].Parent then
					local w = math.max(math.clamp(b[2] / 100, 0, 1), b[2] > 0 and 0.04 or 0)
					b[1].Size = UDim2.new(0, 0, 1, 0)
					motionTween(b[1], TweenInfo.new(0.45, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
						{ Size = UDim2.new(w, 0, 1, 0) })
				end
			end
		end)
	end

	local summaryLbl = Instance.new("TextLabel", advCard)
	summaryLbl.LayoutOrder = 5
	summaryLbl.Size = UDim2.new(1, 0, 0, 0)
	summaryLbl.AutomaticSize = Enum.AutomaticSize.Y
	summaryLbl.BackgroundTransparency = 1
	-- Usar constante DS en vez de número mágico para consistencia
	summaryLbl.Font = Enum.Font.Gotham; summaryLbl.TextSize = DS.text.sm
	summaryLbl.TextColor3 = C.text
	summaryLbl.TextWrapped = true
	summaryLbl.TextXAlignment = Enum.TextXAlignment.Left
	summaryLbl.TextYAlignment = Enum.TextYAlignment.Top
	summaryLbl.Text = buildSummary(data, altScore)
	themed(summaryLbl, "TextColor3", "text")

	-- RAP llega async → recalcula Influencia (usa el RAP cacheado si ya está)
	local advFor = data.UserId
	withRAP(function(rapVal)
		if currentData == nil or currentData.UserId ~= advFor then return end
		if not advCard.Parent then return end
		if rapVal and rapVal > 0 then
			local ns, nl, nc = computeInfluence(data, rapVal)
			inflActual = ns
			motionTween(inflFill, TweenInfo.new(0.3, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
				{ Size = UDim2.new(math.clamp(ns/100, 0, 1), 0, 1, 0) })
			inflFill.BackgroundColor3 = nc
			inflVal.Text = string.format("%d/100 · %s (incl. RAP)", ns, nl)
			inflVal.TextColor3 = nc
		end
	end)

	-- Los desgloses son la letra pequeña del modelo: solo en modo avanzado.
	-- Por defecto plegados; al pulsar el toggle se despliegan.
	if Shield.adv() then
		-- Tarjeta colapsable de Confianza (usa DS.makeCard para consistencia visual)
		do
			local trustBody = "Puntaje heurístico, no oficial. Desglose:\n• " .. table.concat(trustReasons, "\n• ")
			local tCard = DS.makeCard(analysisScroll, {order = 2})
			animateCardIn(tCard, 0.05)

			local tTitle = Instance.new("TextLabel", tCard)
			tTitle.LayoutOrder = 0; tTitle.Size = UDim2.new(1, 0, 0, 20)
			tTitle.BackgroundTransparency = 1
			tTitle.Font = Enum.Font.GothamBold; tTitle.TextSize = DS.text.md
			themed(tTitle, "TextColor3", "titulo")
			tTitle.Text = "Detalle de Confianza"
			tTitle.TextXAlignment = Enum.TextXAlignment.Left

			local tToggle = Instance.new("TextButton", tCard)
			tToggle.LayoutOrder = 1; tToggle.Size = UDim2.new(1, 0, 0, 16)
			tToggle.BackgroundTransparency = 1
			tToggle.Font = Enum.Font.Gotham; tToggle.TextSize = DS.text.xs
			tToggle.TextColor3 = C.subtext
			tToggle.Text = "Detalle ▸"
			tToggle.TextXAlignment = Enum.TextXAlignment.Left
			themed(tToggle, "TextColor3", "subtext")

			local tBody = Instance.new("TextLabel", tCard)
			tBody.LayoutOrder = 2; tBody.Size = UDim2.new(1, 0, 0, 0)
			tBody.AutomaticSize = Enum.AutomaticSize.Y
			tBody.BackgroundTransparency = 1
			tBody.Font = Enum.Font.Gotham; tBody.TextSize = DS.text.md
			tBody.TextColor3 = C.text; tBody.TextWrapped = true
			tBody.TextXAlignment = Enum.TextXAlignment.Left
			tBody.TextYAlignment = Enum.TextYAlignment.Top
			tBody.Text = trustBody
			themed(tBody, "TextColor3", "text")
			local tSet = _G.NXSmoothReveal(tBody, 0)

			local tOpen = false
			tToggle.MouseButton1Click:Connect(function()
				tOpen = not tOpen
				tToggle.Text = tOpen and "▾ Ocultar" or "Detalle ▸"
				tSet(tOpen, true)
			end)
		end

		-- Tarjeta colapsable de Riesgo ALT (usa DS.makeCard para consistencia visual)
		do
			local altFactorsTxt = (#altSignals == 0)
				and "Factores detectados:\n(ninguno relevante)"
				or  ("Factores detectados:\n✓ " .. table.concat(altSignals, "\n✓ "))
			local bd = {}
			for _, b in ipairs(altBreakdown) do
				bd[#bd + 1] = string.format("• %s: %d/100 (peso %d%%)", b[1], b[2], b[3])
			end
			local altBody = altFactorsTxt
				.. "\n\nDesglose ponderado (riesgo por área):\n" .. table.concat(bd, "\n")
				.. "\n\nHeurística sobre datos públicos: no prueba que la cuenta sea un alt."

			local aCard = DS.makeCard(analysisScroll, {order = 3})
			animateCardIn(aCard, 0.10)

			local aTitle = Instance.new("TextLabel", aCard)
			aTitle.LayoutOrder = 0; aTitle.Size = UDim2.new(1, 0, 0, 20)
			aTitle.BackgroundTransparency = 1
			aTitle.Font = Enum.Font.GothamBold; aTitle.TextSize = DS.text.md
			themed(aTitle, "TextColor3", "titulo")
			aTitle.Text = "Detalle de Riesgo ALT"
			aTitle.TextXAlignment = Enum.TextXAlignment.Left

			local aToggle = Instance.new("TextButton", aCard)
			aToggle.LayoutOrder = 1; aToggle.Size = UDim2.new(1, 0, 0, 16)
			aToggle.BackgroundTransparency = 1
			aToggle.Font = Enum.Font.Gotham; aToggle.TextSize = DS.text.xs
			aToggle.TextColor3 = C.subtext
			aToggle.Text = "Detalle ▸"
			aToggle.TextXAlignment = Enum.TextXAlignment.Left
			themed(aToggle, "TextColor3", "subtext")

			local aBody = Instance.new("TextLabel", aCard)
			aBody.LayoutOrder = 2; aBody.Size = UDim2.new(1, 0, 0, 0)
			aBody.AutomaticSize = Enum.AutomaticSize.Y
			aBody.BackgroundTransparency = 1
			aBody.Font = Enum.Font.Gotham; aBody.TextSize = DS.text.md
			aBody.TextColor3 = C.text; aBody.TextWrapped = true
			aBody.TextXAlignment = Enum.TextXAlignment.Left
			aBody.TextYAlignment = Enum.TextYAlignment.Top
			aBody.Text = altBody
			themed(aBody, "TextColor3", "text")
			local aSet = _G.NXSmoothReveal(aBody, 0)

			local aOpen = false
			aToggle.MouseButton1Click:Connect(function()
				aOpen = not aOpen
				aToggle.Text = aOpen and "▾ Ocultar" or "Detalle ▸"
				aSet(aOpen, true)
			end)
		end
	end

	local mutualCard = addNoteCard(analysisScroll,
		"Amigos en común",
		(data.UserId == player.UserId) and "Estás viendo tu propia cuenta." or "Calculando...")
	mutualCard.LayoutOrder = 4
	animateCardIn(mutualCard, 0.15)

	if data.UserId ~= player.UserId then
		local renderedFor = data.UserId
		task.spawn(function()
			if searchGen ~= renderGen then return end
			local mutual, motivo
			if data._mutualCached ~= nil then
				mutual = data._mutualCached or nil
			else
				mutual, motivo = getMutualFriends(data.UserId)
				if searchGen ~= renderGen then return end
				if motivo ~= "opsec" then data._mutualCached = mutual or false end
			end
			if currentData == nil or currentData.UserId ~= renderedFor then return end
			if not mutualCard.Parent then return end
			if not mutual then mutualCard.Visible = false; return end
			local txt
			if #mutual == 0 then
				txt = "No tienen amigos en común."
			else
				txt = "Tienes " .. #mutual .. " amigo(s) en común:\n• "
					.. table.concat(mutual, "\n• ")
			end
			poner(mutualCard, txt)
		end)
	end

end

-- Hook del tema en vivo: al cambiar color, repaint() pinta el chrome y
-- rerenderCurrent reconstruye las pestañas de contenido con el tema nuevo.
rerenderCurrent = function()
	if currentData then
		pcall(render, currentData, true)   -- true = sin animación de entrada (solo re-pinta el tema)
	end
end

-- ====================== PESTAÑA AJUSTES (rediseño con DS) ======================
-- Un título y una tarjeta por grupo; dentro, una fila por ajuste separadas por líneas.
do
	local DS = _G.NXDS
	local GRUPOS = { "Apariencia", "Rendimiento", "Notificaciones", "Análisis", "Privacidad y seguridad" }
	local tarjetas = {}
	local A = {}
	DS.ajustes = A

	local function grupo(n)
		if not tarjetas[n] then
			DS.makeSectionHeader(settingsScroll, GRUPOS[n], n * 10)
			tarjetas[n] = DS.makeCard(settingsScroll, { order = n * 10 + 1 })
		end
		return tarjetas[n]
	end

	-- Fila: título y texto a la izquierda; interruptor a la derecha, a la altura del
	-- título. Sin onToggle queda el hueco libre para otro control de 'ancho' px.
	-- 'donde' es el número de grupo o un bloque de sub-opciones.
	function A.fila(donde, orden, titulo, desc, on, onToggle, ancho)
		local parent = type(donde) == "number" and grupo(donde) or donde
		if orden > 1 and parent ~= donde then
			local l = Instance.new("Frame", parent)
			l.Name = "Linea"
			l.LayoutOrder = orden * 10 - 1
			l.Size = UDim2.new(1, 0, 0, 1)
			l.BorderSizePixel = 0
			l.BackgroundTransparency = 0.4
			themed(l, "BackgroundColor3", "divider")
		end
		ancho = ancho or 40
		local f = Instance.new("Frame", parent)
		f.LayoutOrder = orden * 10
		f.Size = UDim2.new(1, 0, 0, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		f.BackgroundTransparency = 1
		local col = Instance.new("Frame", f)
		col.Size = UDim2.new(1, -ancho - 16, 0, 0)
		col.AutomaticSize = Enum.AutomaticSize.Y
		col.BackgroundTransparency = 1
		local lay = Instance.new("UIListLayout", col)
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.Padding = UDim.new(0, 2)
		for i, t in ipairs({ titulo, desc }) do
			local l = Instance.new("TextLabel", col)
			l.LayoutOrder = i
			l.Size = UDim2.new(1, 0, 0, i == 1 and 20 or 0)
			if i == 2 then l.AutomaticSize = Enum.AutomaticSize.Y; l.TextWrapped = true
			else l.TextTruncate = Enum.TextTruncate.AtEnd end
			l.BackgroundTransparency = 1
			l.Font = i == 1 and Enum.Font.GothamBold or Enum.Font.Gotham
			l.TextSize = i == 1 and DS.text.md or DS.text.xs
			l.TextXAlignment = Enum.TextXAlignment.Left
			l.Text = t
			themed(l, "TextColor3", i == 1 and "text" or "subtext")
		end
		if not onToggle then return f end
		local sw, setOn = DS._makeSwitch(f, on, onToggle)
		sw.AnchorPoint = Vector2.new(1, 0)
		sw.Position = UDim2.fromScale(1, 0)
		return f, sw, setOn
	end

	-- Bloque bajo una fila (sub-opciones), con sangría.
	function A.sub(n, orden, sangria)
		local f = Instance.new("Frame", grupo(n))
		f.LayoutOrder = orden * 10 + 1
		f.Size = UDim2.new(1, 0, 0, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		f.BackgroundTransparency = 1
		Instance.new("UIPadding", f).PaddingLeft = UDim.new(0, sangria or 14)
		local lay = Instance.new("UIListLayout", f)
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.Padding = UDim.new(0, 8)
		return f
	end

	-- Con el interruptor principal apagado, sus sub-opciones se ven tenues y no responden.
	local PROPS = { "BackgroundTransparency", "TextTransparency", "Transparency" }
	local originales = setmetatable({}, { __mode = "k" })
	function A.activar(bloque, on)
		local orig = originales[bloque]
		if not orig then
			orig = {}
			originales[bloque] = orig
			for _, d in ipairs(bloque:GetDescendants()) do
				local texto = d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")
				for i, prop in ipairs(PROPS) do
					local vale = i == 1 and d:IsA("GuiObject") or i == 2 and texto or i == 3 and d:IsA("UIStroke")
					if vale and d[prop] < 1 then orig[#orig + 1] = { d, prop, d[prop] } end
				end
			end
		end
		for _, o in ipairs(orig) do o[1][o[2]] = on and o[3] or 1 - (1 - o[3]) * 0.4 end
		for _, d in ipairs(bloque:GetDescendants()) do
			if d:IsA("GuiButton") then d.Interactable = on
			elseif d:IsA("TextBox") then
				if not on then d:ReleaseFocus() end
				d.TextEditable = on
			end
		end
	end

	local function titleCase(s)
		s = tostring(s)
		return s:sub(1, 1):upper() .. s:sub(2)
	end

	-- Theme selector card
	local function themeLabel(tn)
		local t = THEMES[tn]
		return (t and t._label) or titleCase(tn)
	end

	-- Theme selector card
	local themeFila = DS.ajustes.fila(1, 1, "Temas", "Paleta de color de toda la interfaz. Se aplica al instante.", nil, nil, 150)
	local themeCard = DS.ajustes.sub(1, 1, 0)

	local thInfo = Instance.new("TextLabel", themeFila)     -- tema activo
	thInfo.AnchorPoint = Vector2.new(1, 0)
	thInfo.Position = UDim2.fromScale(1, 0)
	thInfo.Size = UDim2.new(0, 150, 0, 20); thInfo.BackgroundTransparency = 1
	thInfo.Font = Enum.Font.GothamBold; thInfo.TextSize = DS.text.sm
	thInfo.Text = themeLabel(store.theme); thInfo.TextXAlignment = Enum.TextXAlignment.Right
	thInfo.TextTruncate = Enum.TextTruncate.AtEnd
	themed(thInfo, "TextColor3", "accent")

	local function sectionLabel(order, txt)
		local l = Instance.new("TextLabel", themeCard)
		l.LayoutOrder = order; l.Size = UDim2.new(1, 0, 0, 14); l.BackgroundTransparency = 1
		l.Font = Enum.Font.GothamMedium; l.TextSize = DS.text.xs; l.TextColor3 = C.subtext
		l.Text = txt; l.TextXAlignment = Enum.TextXAlignment.Left
		themed(l, "TextColor3", "subtext")
		return l
	end

	local function makeGrid(order)
		local f = Instance.new("Frame", themeCard)
		f.LayoutOrder = order
		f.Size = UDim2.new(1, 0, 0, 0)
		f.AutomaticSize = Enum.AutomaticSize.Y
		f.BackgroundTransparency = 1
		-- Margen interno de 2px: el UIStroke (2px al seleccionar) no se recorta
		-- contra el borde de la tarjeta ni contra el clip de la coleccion.
		local pad = Instance.new("UIPadding", f)
		pad.PaddingLeft = UDim.new(0, 2); pad.PaddingRight = UDim.new(0, 2)
		pad.PaddingTop = UDim.new(0, 2); pad.PaddingBottom = UDim.new(0, 2)
		local g = Instance.new("UIGridLayout", f)
		g.CellSize = UDim2.new(0, 104, 0, 50)
		g.CellPadding = UDim2.new(0, 8, 0, 8)
		g.SortOrder = Enum.SortOrder.LayoutOrder
		g.HorizontalAlignment = Enum.HorizontalAlignment.Center
		-- Celdas responsivas: columnas segun el ancho real, repartiendo el
		-- espacio para que la fila quede llena y centrada (min 96px por celda).
		local function fit()
			local w = f.AbsoluteSize.X - 4
			if w <= 0 then return end
			local gap = 8
			local cols = math.max(1, math.floor((w + gap) / (96 + gap)))
			local cw = math.floor((w - (cols - 1) * gap) / cols)
			g.CellSize = UDim2.new(0, math.min(cw, 150), 0, 50)
		end
		f:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		task.defer(fit)
		return f
	end

	sectionLabel(3, "ESENCIALES")
	local thBtnRow = makeGrid(4)

	local themeButtons = {}
	local function paintThemeButtons()
		for _, b in ipairs(themeButtons) do
			local tn = b:GetAttribute("ThemeKey")
			local sel = (store.theme == tn)
			local own = THEMES[tn]
			local st = b:FindFirstChild("_ThemeStroke")
			if st then
				st.Color = sel and C.accent or ((own and own.border) or C.border)
				st.Transparency = sel and 0 or 0.55
				st.Thickness = sel and 2 or 1
			end
			local bar = b:FindFirstChild("_SelBar")
			if bar then bar.Visible = sel end
		end
	end
	onRepaint(paintThemeButtons)

	local themeOrderNormal = { "arctic", "negro", "azul" }

	local function makeThemeBtn(parent, tn, order)
		local own = THEMES[tn]
		local tb = Instance.new("TextButton", parent)
		tb.LayoutOrder = order
		tb.BackgroundColor3 = own.bg
		tb.AutoButtonColor = false
		tb.Text = ""; tb.BorderSizePixel = 0
		tb:SetAttribute("ThemeKey", tn)
		Instance.new("UICorner", tb).CornerRadius = DS.corner.sm
		local grad = Instance.new("UIGradient", tb)
		grad.Color = ColorSequence.new(own.card, own.bg)
		grad.Rotation = 90

		local name = Instance.new("TextLabel", tb)
		name.BackgroundTransparency = 1
		name.Position = UDim2.fromOffset(9, 7)
		name.Size = UDim2.new(1, -18, 0, 16)
		name.Font = Enum.Font.GothamBold; name.TextSize = DS.text.sm
		name.TextColor3 = own.text; name.Text = themeLabel(tn)
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.TextTruncate = Enum.TextTruncate.AtEnd

		local sw = Instance.new("Frame", tb)
		sw.BackgroundTransparency = 1
		sw.Position = UDim2.new(0, 9, 1, -17)
		sw.Size = UDim2.new(1, -18, 0, 9)
		local sl = Instance.new("UIListLayout", sw)
		sl.FillDirection = Enum.FillDirection.Horizontal
		sl.Padding = UDim.new(0, 4)
		for i, role in ipairs({ "accent", "good", "warn", "bad", "subtext" }) do
			local d = Instance.new("Frame", sw)
			d.LayoutOrder = i
			d.Size = (i == 1) and UDim2.fromOffset(22, 9) or UDim2.fromOffset(9, 9)
			d.BackgroundColor3 = own[role]
			d.BorderSizePixel = 0
			Instance.new("UICorner", d).CornerRadius = UDim.new(1, 0)
		end

		local bar = Instance.new("Frame", tb)
		bar.Name = "_SelBar"
		bar.AnchorPoint = Vector2.new(1, 0)
		bar.Position = UDim2.new(1, -8, 0, 11)
		bar.Size = UDim2.fromOffset(6, 6)
		bar.BackgroundColor3 = own.accent
		bar.BorderSizePixel = 0
		bar.Visible = false
		Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)

		local st = Instance.new("UIStroke", tb)
		st.Name = "_ThemeStroke"
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Thickness = 1
		st.Transparency = 0.55
		st.Color = own.border
		table.insert(themeButtons, tb)
		tb.MouseButton1Click:Connect(function()
			setTheme(tn)
			thInfo.Text = themeLabel(tn)
			paintThemeButtons()
		end)
	end

	for i, tn in ipairs(themeOrderNormal) do
		makeThemeBtn(thBtnRow, tn, i)
	end

	-- Coleccion completa: oculta tras "Mostrar mas" para no saturar la tarjeta.
	local extra = _G._NX_THEME_EXTRA or {}
	local extraLbl = sectionLabel(6, "COLECCION  ·  " .. #extra .. " PALETAS")
	local extraGrid = makeGrid(7)
	-- Contenedor recortado: su alto se anima entre 0 y el alto real de la grilla.
	local extraClip = Instance.new("Frame", themeCard)
	extraClip.LayoutOrder = 7
	extraClip.BackgroundTransparency = 1
	extraClip.ClipsDescendants = true
	extraClip.Size = UDim2.new(1, 0, 0, 0)
	-- Titulo y grilla viven DENTRO del clip: nada cambia de Visible al
	-- colapsar, asi el layout de la tarjeta no salta al terminar.
	local extraList = Instance.new("UIListLayout", extraClip)
	extraList.SortOrder = Enum.SortOrder.LayoutOrder
	extraList.Padding = UDim.new(0, 8)
	extraLbl.Parent = extraClip; extraLbl.LayoutOrder = 1
	extraGrid.Parent = extraClip; extraGrid.LayoutOrder = 2
	local extraLayout = extraList
	for i, tn in ipairs(extra) do
		makeThemeBtn(extraGrid, tn, i)
	end

	local moreBtn = Instance.new("TextButton", themeCard)
	moreBtn.LayoutOrder = 5
	moreBtn.Size = UDim2.new(1, 0, 0, 30)
	moreBtn.AutoButtonColor = false
	moreBtn.BorderSizePixel = 0
	moreBtn.BackgroundColor3 = C.surfaceHover
	moreBtn.Font = Enum.Font.GothamMedium; moreBtn.TextSize = DS.text.sm
	moreBtn.TextColor3 = C.text
	themed(moreBtn, "BackgroundColor3", "surfaceHover")
	themed(moreBtn, "TextColor3", "text")
	Instance.new("UICorner", moreBtn).CornerRadius = DS.corner.sm
	local mbSt = Instance.new("UIStroke", moreBtn)
	mbSt.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	mbSt.Transparency = 0.6
	themed(mbSt, "Color", "border")

	local open = false   -- siempre plegado al iniciar; la paleta guardada se restaura aparte
	local clipTween
	local function fullH()
		return extraLayout and extraLayout.AbsoluteContentSize.Y or 0
	end
	local function setOpen(v, animate)
		open = v
		moreBtn.Text = v and "Mostrar menos" or ("Mostrar mas  ·  " .. #extra .. " paletas")
		if clipTween then clipTween:Cancel(); clipTween = nil end
		local target = UDim2.new(1, 0, 0, v and fullH() or 0)
		if animate and ANIM.enabled then
			-- Quart Out en ambos sentidos: sin rebote ni elastico.
			clipTween = TweenService:Create(extraClip,
				TweenInfo.new(v and 0.32 or 0.26, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
				{ Size = target })
			local myTween = clipTween
			clipTween.Completed:Connect(function(state)
				if clipTween == myTween then clipTween = nil end
			end)
			clipTween:Play()
		else
			extraClip.Size = target
		end
	end
	-- Si el ancho cambia y reordena la grilla, ajusta el alto cuando esta abierto.
	if extraLayout then
		extraLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
			if open and not clipTween then extraClip.Size = UDim2.new(1, 0, 0, fullH()) end
		end)
	end
	setOpen(open, false)
	moreBtn.MouseButton1Click:Connect(function() setOpen(not open, true) end)

	paintThemeButtons()

	-- NX Head Tags toggle
	DS.ajustes.fila(1, 3, "NX Head Tags",
		"Muestra/oculta los tags de todos los jugadores. Para ocultar solo el tuyo, usa el interruptor de tu tag.",
		store.headTags ~= false, function(on)
			store.headTags = on
			saveStore()
			if _G.NXHeadTags then
				_G.NXHeadTags.SetEnabled(on)
			end
		end)

	-- Animations toggle
	DS.ajustes.fila(1, 2, "Animaciones",
		"Transiciones y efectos de la interfaz (y el brillo de los head tags).",
		store.animations ~= false, function(on)
			store.animations = on
			saveStore()
			setAnimationsEnabled(on)
		end)

	-- NX Shields card (keeps manual switch logic for verification feedback)
	DS.ajustes.fila(5, 1, "NX Shields", "Verificación de APIs y datos antes de mostrarlos.")
	local shCard = DS.ajustes.sub(5, 1)

	local function filaProteccion(orden, nombre, clave)
		local fila = Instance.new("Frame", shCard)
		fila.LayoutOrder = orden; fila.Size = UDim2.new(1, 0, 0, 28); fila.BackgroundTransparency = 1

		local et = Instance.new("TextLabel", fila)
		et.Size = UDim2.new(0.4, 0, 1, 0)
		et.BackgroundTransparency = 1
		et.Font = Enum.Font.GothamMedium; et.TextSize = DS.text.md; et.TextColor3 = C.text
		et.Text = nombre; et.TextXAlignment = Enum.TextXAlignment.Left
		et.TextTruncate = Enum.TextTruncate.AtEnd
		themed(et, "TextColor3", "text")

		local est = Instance.new("TextLabel", fila)
		est.AnchorPoint = Vector2.new(1, 0.5)
		est.Position = UDim2.new(1, -46, 0.5, 0)
		est.Size = UDim2.new(0.5, -46, 1, 0)
		est.BackgroundTransparency = 1
		est.Font = Enum.Font.GothamBold; est.TextSize = DS.text.xs
		est.TextXAlignment = Enum.TextXAlignment.Right
		est.TextTruncate = Enum.TextTruncate.AtEnd

		local sw, setOn, setBusy
		sw, setOn, setBusy = Shield.makeSwitch(fila, Shield.flags[clave], function(on)
			setBusy(true)
			est.Text = "verificando…"; est.TextColor3 = C.warn
			Shield.setFlag(clave, on, function(ok, detalle)
				setBusy(false)
				if not on then
					est.Text = "Desactivado"; est.TextColor3 = C.subtext
				elseif ok then
					est.Text = "Activo"; est.TextColor3 = C.good
				else
					est.Text = "Falló"; est.TextColor3 = C.bad
					statusLabel.Text = nombre .. ": No disponible"
				end
			end)
		end)
		sw.AnchorPoint = Vector2.new(1, 0.5)
		sw.Position = UDim2.new(1, 0, 0.5, 0)

		local function refrescar()
			local on = Shield.flags[clave]
			setOn(on, false)
			if Shield.busy == clave then
				est.Text = "verificando…"; est.TextColor3 = C.warn
			elseif not on then
				est.Text = "Desactivado"; est.TextColor3 = C.subtext
			else
				local t = Shield.lastTest and Shield.lastTest[clave]
				if t and not t.ok then
					est.Text = "Falló"; est.TextColor3 = C.bad
				else
					est.Text = "Activo"; est.TextColor3 = C.good
				end
			end
		end
		refrescar()
		Shield.onChange(refrescar)
		onRepaint(refrescar)
	end

	filaProteccion(10, "Verificación API",    "api")
	filaProteccion(11, "Validación de datos", "data")

	local shNota = Instance.new("TextLabel", shCard)
	shNota.LayoutOrder = 12; shNota.Size = UDim2.new(1, 0, 0, 0)
	shNota.AutomaticSize = Enum.AutomaticSize.Y
	shNota.BackgroundTransparency = 1
	shNota.Font = Enum.Font.Gotham; shNota.TextSize = DS.text.xs; shNota.TextColor3 = C.textDisabled
	shNota.Text = "Apagarlas no es cosmético: los datos pasan sin filtrar y los análisis dejan de bloquearse."
	shNota.TextXAlignment = Enum.TextXAlignment.Left
	shNota.TextWrapped = true
	themed(shNota, "TextColor3", "textDisabled")
end

-- ====================== AJUSTES · MODO AVANZADO ======================
do
	local DS = _G.NXDS
	DS.ajustes.fila(4, 2, "Modo avanzado",
		"Desgloses del modelo, detalle de integridad, identificadores, recolección profunda y estado por fuente en Huella.",
		store.advanced == true, function(on)
			store.advanced = on
			saveStore()
			-- render() ya resetea Huella; un segundo reset la reconstruía dos
			-- veces (peticiones duplicadas). Solo se resetea si no hay perfil.
			if currentData and rerenderCurrent then pcall(rerenderCurrent)
			elseif _G.NXOSINT and _G.NXOSINT.reset then pcall(_G.NXOSINT.reset) end
		end)
end

-- ====================== AJUSTES · MODO OPSEC ======================
do
	local DS = _G.NXDS
	DS.ajustes.fila(5, 2, "Modo OPSEC",
		"Consultas a Roblox por el worker primero y nunca con la sesión del cliente. Más privado; puede ser algo más lento. Si el worker falla se consulta directo y se avisa.",
		store.opsec ~= false, function(on)
			store.opsec = on
			saveStore()
			_G._NXHttp.cache = {}; _G._NXHttp.n = 0; _G._NXHttp.bytes = 0   -- no reutilizar respuestas del otro modo
		end)
end

-- ====================== AJUSTES · DESBLOQUEAR FPS ======================
-- Apagado por defecto. setfpscap(0) = sin límite. Al apagarlo se vuelve al límite
-- de los ajustes de Roblox (o a 60 si no se puede leer).
do
	local DS = _G.NXDS
	local soportado = type(setfpscap) == "function"

	local function aplicar(on)
		local cap = 0
		if not on then
			local ok, v = pcall(function() return UserSettings():GetService("UserGameSettings").FramerateCap end)
			cap = (ok and type(v) == "number" and v > 0) and v or 60
		end
		return (pcall(setfpscap, cap))
	end

	local fila, _, setOn, estado
	fila, _, setOn = DS.ajustes.fila(2, 1, "Desbloquear FPS",
		"Quita el límite de FPS. Puede subir el consumo y la temperatura del equipo. Al apagarlo vuelve el límite de Roblox.",
		soportado and store.fpsUnlock == true, function(on)
			estado.Text = ""
			if not aplicar(on) then
				on = false
				setOn(false, false)
				estado.Text = "Falló"
			end
			store.fpsUnlock = on
			saveStore()
		end)

	estado = Instance.new("TextLabel", fila)               -- solo dice algo si no se pudo aplicar
	estado.AnchorPoint = Vector2.new(1, 0)
	estado.Position = UDim2.new(1, -50, 0, 0)
	estado.Size = UDim2.fromOffset(110, 20)
	estado.BackgroundTransparency = 1
	estado.Font = Enum.Font.GothamBold; estado.TextSize = DS.text.xs
	estado.TextXAlignment = Enum.TextXAlignment.Right
	estado.Text = soportado and "" or "No disponible"
	themed(estado, "TextColor3", soportado and "bad" or "subtext")

	if not soportado then
		DS.ajustes.activar(fila, false)
	elseif store.fpsUnlock == true then
		aplicar(true)
	end
end

-- ====================== AJUSTES · NOTIFICACIÓN DE BIENVENIDA ======================
do
	local DS, B = _G.NXDS, _G.NXBienvenida
	local sub
	DS.ajustes.fila(3, 1, "Notificación de bienvenida",
		"Saludo al iniciar. Escribe el nombre que quieres ver o déjalo vacío para usar tu DisplayName. No cambia tu nombre en Roblox.",
		store.welcomeOn ~= false, function(on)
			store.welcomeOn = on
			saveStore()
			DS.ajustes.activar(sub, on)
		end)
	sub = DS.ajustes.sub(3, 1)
	local fila = Instance.new("Frame", sub)
	fila.Size = UDim2.new(1, 0, 0, DS.h.button)
	fila.BackgroundTransparency = 1

	local caja = Instance.new("TextBox", fila)
	caja.Name = "NombreBienvenida"
	caja.Size = UDim2.new(1, -118, 1, 0)
	caja.BorderSizePixel = 0
	caja.Font = Enum.Font.Gotham
	caja.TextSize = DS.text.md
	caja.TextXAlignment = Enum.TextXAlignment.Left
	caja.TextTruncate = Enum.TextTruncate.AtEnd
	caja.ClearTextOnFocus = false
	caja.PlaceholderText = B.original()
	caja.Text = B.limpiar(store.welcomeName)
	themed(caja, "BackgroundColor3", "input")
	themed(caja, "TextColor3", "text")
	themed(caja, "PlaceholderColor3", "subtext")
	Instance.new("UICorner", caja).CornerRadius = DS.corner.sm
	local pad = Instance.new("UIPadding", caja)
	pad.PaddingLeft = UDim.new(0, 10); pad.PaddingRight = UDim.new(0, 10)
	local st = Instance.new("UIStroke", caja)
	st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	st.Transparency = 0.3
	themed(st, "Color", "border")

	local function guardar()
		local n = B.limpiar(caja.Text)
		caja.Text = n
		if n == "" then n = nil end
		if store.welcomeName ~= n then
			store.welcomeName = n
			saveStore()
		end
	end
	caja.FocusLost:Connect(guardar)

	local probar = DS.makeButton(fila, "Probar", "primary", { size = UDim2.new(0, 110, 1, 0) })
	probar.AnchorPoint = Vector2.new(1, 0)
	probar.Position = UDim2.new(1, 0, 0, 0)
	probar.MouseButton1Click:Connect(function()
		guardar()
		B.mostrar()
	end)
	DS.ajustes.activar(sub, store.welcomeOn ~= false)
end

-- ====================== AJUSTES · ANÁLISIS RÁPIDO (tecla y notificación) ======================
do
	local DS = _G.NXDS
	local boton, sub, acabar
	-- Apagado, la tecla no hace nada y sus opciones quedan tenues.
	local function opciones(on) DS.ajustes.activar(sub, on) end
	DS.ajustes.fila(4, 1, "Análisis rápido",
		"Una tecla analiza a la persona más cercana. Apágalo para desactivarla.",
		store.quickAnalyze ~= false, function(on)
			store.quickAnalyze = on
			saveStore()
			if not on then acabar() end                   -- por si estaba esperando una tecla
			opciones(on)
		end)
	sub = DS.ajustes.sub(4, 1)
	DS.ajustes.fila(sub, 2, "Mostrar notificación",
		"Aviso superior con el progreso. Si lo apagas, la tecla sigue funcionando sin avisar.",
		store.analyzeNotify ~= false, function(on)
			store.analyzeNotify = on
			saveStore()
		end)

	local filaTecla = DS.ajustes.fila(sub, 1, "Tecla",
		"Pulsa el botón y después la tecla que quieras. Retroceso la quita; un clic cancela.", nil, nil, 160)
	boton = DS.makeButton(filaTecla, "", "primary", { size = UDim2.fromOffset(160, 28) })
	boton.AnchorPoint = Vector2.new(1, 0)
	boton.Position = UDim2.fromScale(1, 0)
	boton.TextSize = DS.text.sm
	boton.AutoLocalize = false
	do
		local pad = boton:FindFirstChildOfClass("UIPadding")
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	end
	-- Teclas que ya usan Roblox o el Analyzer.
	local RESERVADAS = {}
	for _, n in ipairs({ "Unknown", "W", "A", "S", "D", "Space", "Up", "Down", "Left", "Right", "Tab", "Return", "Slash",
		"Backspace", "LeftControl", "RightControl", "LeftShift", "LeftAlt", "RightAlt", "LeftSuper", "RightSuper",
		"BackSlash", "F9", "F11", "F12", HIDE_KEY.Name }) do RESERVADAS[n] = true end

	-- GetStringForKeyCode solo se usa para signos de un carácter; el resto sale del
	-- nombre de la tecla.
	local NOMBRES = { Insert = "Insertar", Delete = "Suprimir", Home = "Inicio", End = "Fin", PageUp = "Re Pág",
		PageDown = "Av Pág", CapsLock = "Bloq Mayús", RightShift = "Shift derecho", One = "1", Two = "2", Three = "3",
		Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9", Zero = "0" }
	local function nombreTecla()
		local k = NXWin.teclaAnalisis()
		if not k then return "Agregar Keybind" end
		local n = k.Name
		if #n == 1 or n:match("^F%d+$") then return n end
		if NOMBRES[n] then return NOMBRES[n] end
		local ok, t = pcall(function() return UserInputService:GetStringForKeyCode(k) end)
		if ok and type(t) == "string" and t:match("%S") and utf8.len(t) == 1 then return t end
		return (n:gsub("^Keypad", "Num "):gsub("(%l)(%u)", "%1 %2"))
	end
	local function pintar() boton.Text = nombreTecla() end
	pintar()

	local conn, turno = nil, 0
	function acabar(texto)
		if conn then conn:Disconnect(); conn = nil end
		turno = turno + 1
		local mio = turno
		if texto then
			boton.Text = texto
			task.delay(1.6, function() if turno == mio then pintar() end end)
		else
			pintar()
		end
		task.delay(0.1, function() if not conn then NXWin.capturando = nil end end)   -- esta pulsación no analiza
	end
	boton.MouseButton1Click:Connect(function()
		if conn then return end
		turno = turno + 1
		local mio = turno
		NXWin.capturando = true
		boton.Text = "Pulsa una tecla..."
		conn = track(UserInputService.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
				or input.KeyCode == Enum.KeyCode.Escape then acabar(); return end
			if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
			local n = input.KeyCode.Name
			if n == "Backspace" then store.analyzeKey = ""; saveStore(); acabar(); return end
			if RESERVADAS[n] then acabar("Ya está en uso"); return end
			store.analyzeKey = n
			saveStore()
			acabar()
		end))
		task.delay(8, function() if conn and turno == mio then acabar() end end)
	end)

	opciones(store.quickAnalyze ~= false)
end

do
	local creditCard = Instance.new("Frame", settingsScroll)
	creditCard.LayoutOrder = 99
	creditCard.Size = UDim2.new(1, 0, 0, 0)
	creditCard.AutomaticSize = Enum.AutomaticSize.Y
	creditCard.BackgroundColor3 = C.surface
	creditCard.BackgroundTransparency = 0.3
	creditCard.BorderSizePixel = 0
	Instance.new("UICorner", creditCard).CornerRadius = UDim.new(0, 8)
	themed(creditCard, "BackgroundColor3", "surface")
	local cst = Instance.new("UIStroke", creditCard)
	cst.Color = C.border; cst.Thickness = 1; cst.Transparency = 0.7
	themed(cst, "Color", "border")
	local cp = Instance.new("UIPadding", creditCard)
	cp.PaddingTop = UDim.new(0, 10); cp.PaddingBottom = UDim.new(0, 10)
	cp.PaddingLeft = UDim.new(0, 12); cp.PaddingRight = UDim.new(0, 12)
	local cLay = Instance.new("UIListLayout", creditCard)
	cLay.Padding = UDim.new(0, 4); cLay.SortOrder = Enum.SortOrder.LayoutOrder
	cLay.HorizontalAlignment = Enum.HorizontalAlignment.Center

	local cTitle = Instance.new("TextLabel", creditCard)
	cTitle.LayoutOrder = 1; cTitle.Size = UDim2.new(1, 0, 0, 16)
	cTitle.BackgroundTransparency = 1
	cTitle.Font = Enum.Font.GothamBold; cTitle.TextSize = 12
	cTitle.TextColor3 = C.accent; cTitle.Text = "Roblox Profile Analyzer"
	cTitle.TextXAlignment = Enum.TextXAlignment.Center
	themed(cTitle, "TextColor3", "accent")

	local cVer = Instance.new("TextLabel", creditCard)
	cVer.LayoutOrder = 2; cVer.Size = UDim2.new(1, 0, 0, 14)
	cVer.BackgroundTransparency = 1
	cVer.Font = Enum.Font.Gotham; cVer.TextSize = 11
	cVer.TextColor3 = C.subtext; cVer.Text = "v3.9.3 · © 2024-2026 dreennx"
	cVer.TextXAlignment = Enum.TextXAlignment.Center
	themed(cVer, "TextColor3", "subtext")

	local cDesc = Instance.new("TextLabel", creditCard)
	cDesc.LayoutOrder = 3; cDesc.Size = UDim2.new(1, 0, 0, 0)
	cDesc.AutomaticSize = Enum.AutomaticSize.Y
	cDesc.BackgroundTransparency = 1
	cDesc.Font = Enum.Font.Gotham; cDesc.TextSize = 10
	cDesc.TextColor3 = C.textDisabled
	cDesc.TextWrapped = true
	cDesc.Text = "Software privado. Queda prohibida su copia, distribucion o modificacion sin autorizacion del autor."
	cDesc.TextXAlignment = Enum.TextXAlignment.Center
	themed(cDesc, "TextColor3", "textDisabled")
end

-- ====================== NX CONTROL CENTER (Panel Admin) ======================
-- Pestaña exclusiva para administradores (permissions.admin == true).
-- Se construye y añade al tab bar dinámicamente desde NXCore.onReady().
-- Secciones: Dashboard · Avisos · Tags · Permisos.
-- Usa los helpers del scope padre: createTab, makeScroll, addRow, C, themed,
-- onRepaint, content, nxTags, player, NXCore.
local function buildAdminPanel()
	local d = NXCore.getData()

	-- ── Página raíz del admin ─────────────────────────────────────────────
	local adminPage = Instance.new("Frame", content)
	adminPage.Size                = UDim2.new(1, 0, 1, 0)
	adminPage.BackgroundTransparency = 1
	adminPage.Visible             = false
	createTab("Admin", adminPage)

	-- ── Sub-navegación horizontal ─────────────────────────────────────────
	local subNav = Instance.new("ScrollingFrame", adminPage)
	subNav.Size                  = UDim2.new(1, 0, 0, 28)
	subNav.BackgroundTransparency = 1
	subNav.BorderSizePixel       = 0
	subNav.ScrollBarThickness    = 2
	subNav.ScrollBarImageColor3  = C.accent
	subNav.ScrollingDirection    = Enum.ScrollingDirection.X
	subNav.CanvasSize            = UDim2.new(0, 0, 0, 0)
	subNav.AutomaticCanvasSize   = Enum.AutomaticSize.X
	themed(subNav, "ScrollBarImageColor3", "accent")
	local snLay = Instance.new("UIListLayout", subNav)
	snLay.FillDirection = Enum.FillDirection.Horizontal
	snLay.Padding       = UDim.new(0, 5)
	snLay.SortOrder     = Enum.SortOrder.LayoutOrder

	-- ── Área de contenido de las sub-secciones ────────────────────────────
	local adminArea = Instance.new("Frame", adminPage)
	adminArea.Size                = UDim2.new(1, 0, 1, -34)
	adminArea.Position            = UDim2.new(0, 0, 0, 34)
	adminArea.BackgroundTransparency = 1

	local subPages   = {}
	local subBtns    = {}
	local activeSub  = nil

	local function showSub(id)
		for k, pg in pairs(subPages) do pg.Visible = (k == id) end
		activeSub = id
		for k, b in pairs(subBtns) do
			b.BackgroundColor3 = (k == id) and C.accent or C.surface
			b.TextColor3       = (k == id) and C.onAccent or C.subtext
		end
	end

	-- Crea un botón de sub-navegación y su página vacía.
	local SUB_SECTIONS = {
		{ id = "dashboard", label = "Dashboard"  },
		{ id = "warnings",  label = "Avisos"      },
		{ id = "tags",      label = "Tags"         },
		{ id = "perms",     label = "Permisos"     },
	}
	for i, sec in ipairs(SUB_SECTIONS) do
		local btn = Instance.new("TextButton", subNav)
		btn.Size             = UDim2.new(0, 84, 0, 24)
		btn.LayoutOrder      = i
		btn.BackgroundColor3 = C.surface
		btn.Text             = sec.label
		btn.Font             = Enum.Font.GothamMedium
		btn.TextSize         = 12
		btn.TextColor3       = C.subtext
		btn.BorderSizePixel  = 0
		btn.AutoButtonColor  = false
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
		subBtns[sec.id] = btn
		btn.MouseButton1Click:Connect(function() showSub(sec.id) end)

		local pg = Instance.new("Frame", adminArea)
		pg.Size                = UDim2.new(1, 0, 1, 0)
		pg.BackgroundTransparency = 1
		pg.Visible             = false
		subPages[sec.id] = pg
	end

	-- Repaint de sub-nav con el tema en vivo.
	onRepaint(function()
		for k, b in pairs(subBtns) do
			b.BackgroundColor3 = (k == activeSub) and C.accent or C.surface
			b.TextColor3       = (k == activeSub) and C.onAccent or C.subtext
		end
	end)

	-- ── Helpers de layout internos ────────────────────────────────────────
	local function aScroll(parent)
		local sf = Instance.new("ScrollingFrame", parent)
		sf.Size                  = UDim2.new(1, 0, 1, 0)
		sf.BackgroundTransparency = 1
		sf.BorderSizePixel       = 0
		sf.ScrollBarThickness    = 4
		sf.ScrollBarImageColor3  = C.accent
		sf.CanvasSize            = UDim2.new(0, 0, 0, 0)
		sf.AutomaticCanvasSize   = Enum.AutomaticSize.Y
		sf.ClipsDescendants      = true
		themed(sf, "ScrollBarImageColor3", "accent")
		local ly = Instance.new("UIListLayout", sf)
		ly.Padding = UDim.new(0, 7); ly.SortOrder = Enum.SortOrder.LayoutOrder
		Instance.new("UIPadding", sf).PaddingRight = UDim.new(0, 6)
		return sf
	end

	-- Tarjeta de estadística grande (número + etiqueta).
	local function statCard(parent, label, value, color, order)
		local card = Instance.new("Frame", parent)
		card.BackgroundColor3 = C.card; card.BorderSizePixel = 0; card.LayoutOrder = order
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)
		local st = Instance.new("UIStroke", card)
		st.Color = color or C.accent; st.Transparency = 0.45; st.Thickness = 1
		themed(card, "BackgroundColor3", "card")
		local colorRole = if color then nil else "accent"
		if colorRole then themed(st, "Color", colorRole) end
		local numLbl = Instance.new("TextLabel", card)
		numLbl.Size                  = UDim2.new(1, 0, 0, 34)
		numLbl.Position              = UDim2.new(0, 0, 0, 8)
		numLbl.BackgroundTransparency = 1
		numLbl.Font                  = Enum.Font.GothamBold
		numLbl.TextSize              = 24
		numLbl.TextColor3            = color or C.accent
		numLbl.Text                  = tostring(value)
		numLbl.TextXAlignment        = Enum.TextXAlignment.Center
		if colorRole then themed(numLbl, "TextColor3", colorRole) end
		local nameLbl = Instance.new("TextLabel", card)
		nameLbl.Size                  = UDim2.new(1, 0, 0, 16)
		nameLbl.Position              = UDim2.new(0, 0, 0, 42)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font                  = Enum.Font.Gotham
		nameLbl.TextSize              = 11
		nameLbl.TextColor3            = C.subtext
		nameLbl.Text                  = label
		nameLbl.TextXAlignment        = Enum.TextXAlignment.Center
		themed(nameLbl, "TextColor3", "subtext")
		return card
	end

	-- Fila de tabla (cabecera o dato).
	local function tRow(parent, cols, isHeader, order)
		local row = Instance.new("Frame", parent)
		row.Size             = UDim2.new(1, -4, 0, isHeader and 22 or 26)
		row.BackgroundColor3 = isHeader and C.surface or C.card
		row.BorderSizePixel  = 0
		row.LayoutOrder      = order
		Instance.new("UICorner", row).CornerRadius = UDim.new(0, 4)
		themed(row, "BackgroundColor3", isHeader and "surface" or "card")
		local colW = 1 / #cols
		for i, txt in ipairs(cols) do
			local c = Instance.new("TextLabel", row)
			c.Size                  = UDim2.new(colW, -4, 1, 0)
			c.Position              = UDim2.new((i - 1) * colW, 2, 0, 0)
			c.BackgroundTransparency = 1
			c.Font                  = isHeader and Enum.Font.GothamBold or Enum.Font.Gotham
			c.TextSize              = isHeader and 11 or 12
			c.TextColor3            = isHeader and C.subtext or C.text
			c.Text                  = tostring(txt)
			c.TextXAlignment        = i == 1 and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
			c.TextTruncate          = Enum.TextTruncate.AtEnd
			themed(c, "TextColor3", isHeader and "subtext" or "text")
		end
		return row
	end

	local function emptyNote(parent, msg, order)
		local lbl = Instance.new("TextLabel", parent)
		lbl.LayoutOrder           = order
		lbl.Size                  = UDim2.new(1, -4, 0, 22)
		lbl.BackgroundTransparency = 1
		lbl.Font                  = Enum.Font.Gotham
		lbl.TextSize              = 12
		lbl.TextColor3            = C.subtext
		lbl.Text                  = msg
		lbl.TextXAlignment        = Enum.TextXAlignment.Left
		themed(lbl, "TextColor3", "subtext")
	end

	-- ── DASHBOARD ─────────────────────────────────────────────────────────
	do
		local sf = aScroll(subPages.dashboard)

		local hdr = Instance.new("TextLabel", sf)
		hdr.LayoutOrder           = 0; hdr.Size = UDim2.new(1, -4, 0, 28)
		hdr.BackgroundTransparency = 1; hdr.Font = Enum.Font.GothamBold
		hdr.TextSize              = 16; hdr.TextColor3 = C.accent
		hdr.Text                  = "NX Control Center  v" .. NXCore.getVersion()
		hdr.TextXAlignment        = Enum.TextXAlignment.Left
		themed(hdr, "TextColor3", "titulo")

		-- Grid 2×2 de stats
		local grid = Instance.new("Frame", sf)
		grid.LayoutOrder           = 1
		grid.Size                  = UDim2.new(1, -4, 0, 136)
		grid.BackgroundTransparency = 1
		local gl = Instance.new("UIGridLayout", grid)
		gl.CellSize    = UDim2.new(0.5, -5, 0, 62)
		gl.CellPadding = UDim2.new(0, 6, 0, 6)
		gl.SortOrder   = Enum.SortOrder.LayoutOrder
		statCard(grid, "Avisos",     NXCore.countOf("warnings"),     C.warn,    1)
		statCard(grid, "Tags NX",    NXCore.countTags(),             C.accent,  2)
		statCard(grid, "Permisos",   NXCore.countOf("permissions"),  C.subtext, 3)

		-- Estado de carga de archivos remotos
		local stCard = _G.NXDS.makeCard(sf, {order = 2})

		local stTitle = Instance.new("TextLabel", stCard)
		stTitle.LayoutOrder = 0; stTitle.Size = UDim2.new(1,0,0,20)
		stTitle.BackgroundTransparency = 1; stTitle.Font = Enum.Font.GothamBold
		stTitle.TextSize = 13; stTitle.TextColor3 = C.accent
		stTitle.Text = "Archivos remotos"; stTitle.TextXAlignment = Enum.TextXAlignment.Left
		themed(stTitle, "TextColor3", "titulo")

		for i, f in ipairs({ {"warnings.json","warnings"}, {"permissions.json","permissions"} }) do
			local ok = not d.failed[f[2]]
			local fRow = Instance.new("Frame", stCard)
			fRow.LayoutOrder = i; fRow.Size = UDim2.new(1,0,0,22); fRow.BackgroundTransparency = 1
			local fName = Instance.new("TextLabel", fRow)
			fName.Size = UDim2.new(1,-70,1,0); fName.BackgroundTransparency = 1
			fName.Font = Enum.Font.Gotham; fName.TextSize = 12; fName.TextColor3 = C.text
			fName.Text = f[1]; fName.TextXAlignment = Enum.TextXAlignment.Left
			themed(fName, "TextColor3", "text")
			local fSt = Instance.new("TextLabel", fRow)
			fSt.Size = UDim2.new(0,66,1,0); fSt.Position = UDim2.new(1,-68,0,0)
			fSt.BackgroundTransparency = 1; fSt.Font = Enum.Font.GothamBold; fSt.TextSize = 12
			fSt.TextColor3 = ok and C.good or C.bad
			fSt.Text = ok and "OK" or "Error"
			fSt.TextXAlignment = Enum.TextXAlignment.Right
		end

		-- Tus permisos
		local myPerms  = NXCore.getPermissions(player.UserId)
		local permCard = Instance.new("Frame", sf)
		permCard.LayoutOrder = 3; permCard.Size = UDim2.new(1,-4,0,0)
		permCard.AutomaticSize = Enum.AutomaticSize.Y
		permCard.BackgroundColor3 = C.card; permCard.BorderSizePixel = 0
		Instance.new("UICorner", permCard).CornerRadius = UDim.new(0, 8)
		themed(permCard, "BackgroundColor3", "card")
		local pp = Instance.new("UIPadding", permCard)
		pp.PaddingTop = UDim.new(0,10); pp.PaddingBottom = UDim.new(0,10)
		pp.PaddingLeft = UDim.new(0,12); pp.PaddingRight = UDim.new(0,12)
		local pLay = Instance.new("UIListLayout", permCard)
		pLay.Padding = UDim.new(0, 5); pLay.SortOrder = Enum.SortOrder.LayoutOrder

		local pTitle = Instance.new("TextLabel", permCard)
		pTitle.LayoutOrder = 0; pTitle.Size = UDim2.new(1,0,0,20)
		pTitle.BackgroundTransparency = 1; pTitle.Font = Enum.Font.GothamBold
		pTitle.TextSize = 13; pTitle.TextColor3 = C.accent
		pTitle.Text = "Tus permisos  (" .. player.DisplayName .. ")"
		pTitle.TextXAlignment = Enum.TextXAlignment.Left
		themed(pTitle, "TextColor3", "titulo")

		for i, pDef in ipairs({
			{"admin","Administrador"},{"canWarn","Puede advertir"},
			{"canManageTags","Gestionar Tags"},{"canAccessBeta","Acceso Beta"},
		}) do
			local has = myPerms[pDef[1]] == true
			local pRow = Instance.new("Frame", permCard)
			pRow.LayoutOrder = i; pRow.Size = UDim2.new(1,0,0,22); pRow.BackgroundTransparency = 1
			local pName = Instance.new("TextLabel", pRow)
			pName.Size = UDim2.new(1,-50,1,0); pName.BackgroundTransparency = 1
			pName.Font = Enum.Font.Gotham; pName.TextSize = 12; pName.TextColor3 = C.text
			pName.Text = pDef[2]; pName.TextXAlignment = Enum.TextXAlignment.Left
			themed(pName, "TextColor3", "text")
			local pVal = Instance.new("TextLabel", pRow)
			pVal.Size = UDim2.new(0,46,1,0); pVal.Position = UDim2.new(1,-48,0,0)
			pVal.BackgroundTransparency = 1; pVal.Font = Enum.Font.GothamBold; pVal.TextSize = 12
			pVal.TextColor3 = has and C.good or C.subtext
			pVal.Text = has and "Si" or "No"
			pVal.TextXAlignment = Enum.TextXAlignment.Right
		end
	end

	-- ── AVISOS ────────────────────────────────────────────────────────────
	do
		local sf = aScroll(subPages.warnings)
		local hdr = Instance.new("TextLabel", sf)
		hdr.LayoutOrder = 0; hdr.Size = UDim2.new(1,-4,0,24)
		hdr.BackgroundTransparency = 1; hdr.Font = Enum.Font.GothamBold
		hdr.TextSize = 14; themed(hdr, "TextColor3", "titulo")
		hdr.Text = "Advertencias  (" .. NXCore.countOf("warnings") .. ")"
		hdr.TextXAlignment = Enum.TextXAlignment.Left

		tRow(sf, {"UserId", "Nivel", "Mensaje"}, true, 1)
		local rOrder = 2
		for uid, w in pairs(d.warnings) do
			if type(w) == "table" then
				tRow(sf, {uid, tostring(w.level or "?"), tostring(w.message or "—")}, false, rOrder)
				rOrder = rOrder + 1
			end
		end
		if rOrder == 2 then emptyNote(sf, "Sin advertencias activas.", 2) end
	end

	-- ── TAGS ──────────────────────────────────────────────────────────────
	do
		local sf = aScroll(subPages.tags)
		local hdr = Instance.new("TextLabel", sf)
		hdr.LayoutOrder = 0; hdr.Size = UDim2.new(1,-4,0,24)
		hdr.BackgroundTransparency = 1; hdr.Font = Enum.Font.GothamBold
		hdr.TextSize = 14; hdr.TextColor3 = C.accent
		hdr.Text = "Tags NX  (" .. NXCore.countTags() .. ")"
		hdr.TextXAlignment = Enum.TextXAlignment.Left
		themed(hdr, "TextColor3", "titulo")

		tRow(sf, {"UserId", "Tag", "Prioridad", "Color"}, true, 1)
		local rOrder = 2
		if type(nxTags) == "table" then
			for uid, t in pairs(nxTags) do
				if type(t) == "table" then
					tRow(sf, {
						uid,
						tostring(t.tag or "—"),
						tostring(t.priority or "—"),
						tostring(t.color or "—"),
					}, false, rOrder)
					rOrder = rOrder + 1
				end
			end
		end
		if rOrder == 2 then emptyNote(sf, "Tags aún cargando o sin datos.", 2) end
	end

	-- ── PERMISOS ──────────────────────────────────────────────────────────
	do
		local sf = aScroll(subPages.perms)
		local hdr = Instance.new("TextLabel", sf)
		hdr.LayoutOrder = 0; hdr.Size = UDim2.new(1,-4,0,24)
		hdr.BackgroundTransparency = 1; hdr.Font = Enum.Font.GothamBold
		hdr.TextSize = 14; hdr.TextColor3 = C.accent
		hdr.Text = "Permisos  (" .. NXCore.countOf("permissions") .. ")"
		hdr.TextXAlignment = Enum.TextXAlignment.Left
		themed(hdr, "TextColor3", "titulo")

		tRow(sf, {"UserId", "Admin", "Advertir", "Tags", "Beta"}, true, 1)
		local rOrder = 2
		for uid, p in pairs(d.permissions) do
			if type(p) == "table" then
				tRow(sf, {
					uid,
					p.admin         and "Si" or "—",
					p.canWarn       and "Si" or "—",
					p.canManageTags and "Si" or "—",
					p.canAccessBeta and "Si" or "—",
				}, false, rOrder)
				rOrder = rOrder + 1
			end
		end
		if rOrder == 2 then emptyNote(sf, "Sin permisos configurados.", 2) end
	end

	-- Mostrar dashboard al abrir el panel admin.
	showSub("dashboard")
end

-- ====================== FLUJO PRINCIPAL ======================
local analyzing = false

-- ====================== ANIMACIÓN DE ANÁLISIS · "NX Flow" ======================
-- Escáner minimalista: TRES servidores en fila que representan el flujo del
-- análisis —  [Request] -> [Processing] -> [Complete]  — con una línea entre
-- cada par y un paquete de datos que viaja de uno al siguiente. Nada más: sin
-- núcleo/hub, sin redes, sin efectos extra.
--
-- NX SCAN SINCRONIZADO: los nodos representan fases reales del análisis.
-- Perfil → APIs (8 sub-indicadores) → Verificación. Callbacks desde gatherData
-- iluminan cada indicador en tiempo real. do...end: locals se liberan.
do
	local FETCH_KEYS = {"Friends","Followers","Following","Groups","Badges","Favorites","CreatedGames","ProfileApi","NameHistory","Presence"}

	local overlay, stage, statusLbl
	local flechas = {}
	local alive, finishing, startedAt, gen = false, false, 0, 0
	local fetchDone = {}
	local profileDone, validationState = false, nil

	local function setStatus(txt, color)
		if statusLbl then statusLbl.Text = txt; statusLbl.TextColor3 = color or C.accent end
	end

	local function countFetched()
		local n = 0
		for _, k in ipairs(FETCH_KEYS) do if fetchDone[k] then n = n + 1 end end
		return n
	end

	local function destroyNow()
		alive = false
		gen = gen + 1
		for _, f in ipairs(flechas) do f.parar() end
		flechas = {}
		if overlay then overlay:Destroy() end
		overlay, stage, statusLbl = nil, nil, nil
		fetchDone, profileDone, validationState = {}, false, nil
	end

	local M = {}

	function M.onProfile()
		if not alive then return end
		profileDone = true
		if NXWin.avance then pcall(NXWin.avance, 0.2) end
		setStatus("Consultando APIs... 0/" .. #FETCH_KEYS)
	end

	function M.onFetch(key)
		if not alive then return end
		fetchDone[key] = true
		local n = countFetched()
		if NXWin.avance then pcall(NXWin.avance, 0.2 + 0.7 * n / #FETCH_KEYS) end
		setStatus("Consultando APIs... " .. n .. "/" .. #FETCH_KEYS)
		if n >= #FETCH_KEYS then
			setStatus("Validando datos...")
		end
	end

	function M.onValidation(state)
		if not alive then return end
		validationState = state
		if NXWin.avance then pcall(NXWin.avance, 0.95) end
	end

	function M.finish(cb)
		local function done()                             -- una sola vez, pase lo que pase
			local fn = cb
			cb = nil
			if fn then task.spawn(fn) end
		end
		if not alive then done(); return end
		if finishing then done(); return end
		finishing = true
		local miGen = gen
		task.spawn(function()
			local spawnOk, spawnErr = pcall(function()
				local elapsed = os.clock() - startedAt
				local minTime = (profileDone and countFetched() >= #FETCH_KEYS) and 0.15 or 0.6
				if elapsed < minTime then task.wait(minTime - elapsed) end
				if miGen ~= gen then done(); return end

				if validationState ~= "verified" and validationState ~= "skipped" and not Shield.adv() then
					validationState = nil   -- "Completed": los datos que falten no son un error
				end
				local finalColor = C.good
				if validationState == "skipped" then finalColor = C.subtext
				elseif validationState == "partial" then finalColor = C.warn
				elseif validationState == "error" or validationState == "incomplete" then finalColor = C.bad end

				for _, f in ipairs(flechas) do
					f.parar()
					motionTween(f.img, TweenInfo.new(0.3), { ImageColor3 = finalColor, Position = f.sitio })
				end

				local statusTxt
				if validationState == "verified" then statusTxt = "Verified"
				elseif validationState == "skipped" then statusTxt = "Sin verificar"
				elseif validationState == "partial" then statusTxt = "Parcial"
				elseif validationState == "error" then statusTxt = "Error"
				else statusTxt = "Completed" end
				setStatus(statusTxt, finalColor)

				task.wait(0.15)
				if miGen ~= gen then done(); return end
				done()
				motionTween(stage, TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { GroupTransparency = 1 })
				motionTween(overlay, TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }, function()
					if miGen == gen then destroyNow() end   -- no cierra un escaneo más nuevo
				end)
			end)
			if not spawnOk then
				destroyNow()
				done()
				_G.NXRegistro.fallo("scan finish error: " .. tostring(spawnErr))
			end
		end)
	end

	function M.stop() destroyNow() end

	function M.start()
		destroyNow()
		gen = gen + 1
		local miGen = gen
		alive, finishing, startedAt = true, false, os.clock()
		fetchDone, profileDone, validationState = {}, false, nil

		overlay = Instance.new("Frame")
		overlay.Name = "ScanOverlay"
		overlay.Position = UDim2.new(0, 0, 0, 0)
		overlay.Size = UDim2.new(1, 0, 1, 0)
		overlay.BackgroundColor3 = C.card
		overlay.BackgroundTransparency = 0.88
		overlay.BorderSizePixel = 0
		overlay.ClipsDescendants = true
		overlay.Active = true
		overlay.ZIndex = 50
		overlay.Parent = content

		stage = Instance.new("CanvasGroup")
		stage.Size = UDim2.new(1, 0, 1, 0)
		stage.BackgroundTransparency = 1
		stage.BorderSizePixel = 0
		stage.GroupTransparency = 1
		stage.ZIndex = 51
		stage.Parent = overlay
		motionTween(stage, TweenInfo.new(0.4, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { GroupTransparency = 0 })

		local pill = Instance.new("Frame", stage)
		pill.AnchorPoint = Vector2.new(0.5, 0)
		pill.Position = UDim2.new(0.5, 0, 0.5, -50)
		pill.Size = UDim2.fromOffset(220, 24)
		pill.BackgroundColor3 = C.card
		pill.BackgroundTransparency = 0.1
		pill.BorderSizePixel = 0
		Instance.new("UICorner", pill).CornerRadius = UDim.new(1, 0)
		local pst = Instance.new("UIStroke", pill)
		pst.Color = C.accent; pst.Transparency = 0.4

		local nxt = _G.NXTheme
		local isGlow = nxt and nxt.isGlow and nxt.isGlow()
		if isGlow then
			pill.BackgroundTransparency = 0.35
			local pillGrad = Instance.new("UIGradient", pill)
			pillGrad.Rotation = 135
			pillGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.5, C.card),
				ColorSequenceKeypoint.new(1, C.card),
			})
			pillGrad.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.80),
				NumberSequenceKeypoint.new(0.5, 0.92),
				NumberSequenceKeypoint.new(1, 1),
			})
			pst.Color = Color3.fromRGB(255, 255, 255)
			pst.Transparency = 0.55
		end

		statusLbl = Instance.new("TextLabel", pill)
		statusLbl.Size = UDim2.new(1, -16, 1, 0)
		statusLbl.Position = UDim2.new(0, 8, 0, 0)
		statusLbl.BackgroundTransparency = 1
		statusLbl.Font = Enum.Font.GothamBold
		statusLbl.TextSize = 12
		statusLbl.TextColor3 = C.accent
		statusLbl.Text = "Obteniendo perfil..."
		statusLbl.TextXAlignment = Enum.TextXAlignment.Center

		-- Dos flechas, ida y vuelta: la luz recorre cada una en su sentido, como los
		-- datos de las APIs, y se deslizan apenas unos píxeles. La de abajo es la misma
		-- imagen girada, así que su luz va sola hacia el otro lado.
		local ANCHO, ALTO = 48, 19
		local grupo = Instance.new("Frame", stage)
		grupo.Name = "Transferencia"
		grupo.AnchorPoint = Vector2.new(0.5, 0.5)
		grupo.Position = UDim2.new(0.5, 0, 0.5, 9)
		grupo.Size = UDim2.fromOffset(ANCHO, 42)
		grupo.BackgroundTransparency = 1

		flechas = {}
		for i = 1, 2 do
			local sentido = i == 1 and 1 or -1
			local img = Instance.new("ImageLabel", grupo)
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			local sitio = UDim2.new(0.5, 0, 0.5, -11 * sentido)
			img.Position = sitio
			img.Size = UDim2.fromOffset(ANCHO, ALTO)
			img.Rotation = i == 1 and 0 or 180
			img.BackgroundTransparency = 1
			img.Image = (_G.NXIcons and _G.NXIcons.flecha) or ""
			img.ImageColor3 = C.accent
			local luz, tweens = nil, {}
			if ANIM.enabled then
				luz = Instance.new("UIGradient", img)
				luz.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.5),
					NumberSequenceKeypoint.new(0.25, 0.5),
					NumberSequenceKeypoint.new(0.55, 0),
					NumberSequenceKeypoint.new(0.65, 0),
					NumberSequenceKeypoint.new(0.85, 0.5),
					NumberSequenceKeypoint.new(1, 0.5),
				})
				luz.Offset = Vector2.new(-0.9, 0)
				img.Position = sitio - UDim2.fromOffset(3 * sentido, 0)
				tweens[1] = TweenService:Create(luz,
					TweenInfo.new(1.1, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1, false, 0),
					{ Offset = Vector2.new(0.8, 0) })
				tweens[2] = TweenService:Create(img,
					TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ Position = sitio + UDim2.fromOffset(3 * sentido, 0) })
				for _, tw in ipairs(tweens) do
					tw:Play()
					registerInfiniteTween(tw)
				end
			end
			flechas[i] = { img = img, sitio = sitio, parar = function()
				for _, tw in ipairs(tweens) do
					pcall(function() tw:Cancel() end)
					local n = table.find(ANIM.infinites, tw)
					if n then table.remove(ANIM.infinites, n) end   -- que no se acumulen de un análisis a otro
				end
				if luz then luz:Destroy(); luz = nil end
			end }
		end
	end

	_G.NXScan = M
end

-- El analizador sigue llamando a esto y nada más; la animación es cosa de _G.NXScan.
function NXWin.startScan()
	if NXWin.cerrarNovedades then NXWin.cerrarNovedades(true) end   -- la animación va en su sitio
	if _G.NXScan then _G.NXScan.start() end
end

-- Texto de estado según el resultado REAL de las verificaciones del análisis.
-- Va como método de Shield (no como local de raíz) para no gastar registros.
function Shield.textoEstado(data)
	local st = data and data._state
	if st ~= "verified" and not Shield.adv() then return "✓ Listo." end   -- el detalle, en modo avanzado
	if st == "verified" then
		if not (Shield.flags.api and Shield.flags.data) then return "Listo · sin verificar (Shields desactivado)." end
		return "✓ Verificado."
	end
	if st == "partial" then
		local n = #Shield.problemas(data)
		return "◑ Parcial · " .. n .. " dato(s) no disponibles."
	end
	if st == "incomplete" then return "Datos incompletos (faltan campos clave)." end
	if st == "error"      then return "✕ Error de validación en los datos." end
	return "✓ Listo."
end

local function unlockTabs()
	NXWin.analyzing = false
	for _, t in ipairs(tabs) do
		t.AutoButtonColor = false   -- nunca true: Roblox pinta un recuadro al pulsar
		TweenService:Create(t, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
	end
	paintTabs(false)
end
-- Avisa UNA vez del resultado a quien lanzó el análisis (análisis rápido).
function NXWin.acabo(bien)
	local fn = NXWin.alTerminar
	NXWin.alTerminar, NXWin.avance = nil, nil
	if fn then pcall(fn, bien) end
end
-- soloId: la entrada es un UserId seguro; nunca se prueba como nombre de usuario.
analyze = function(input, soloId)
	if analyzing then return end
	input = (input or ""):gsub("%s", "")
	if input == "" then return end

	analyzing = true
	NXWin.analyzing = true
	searchGen = searchGen + 1
	local mySearchGen = searchGen

	-- El seguro va ANTES de tocar la interfaz: si algo falla preparándola, igual se libera.
	local failsafeGen = searchGen
	-- 45 s: gatherData puede tardar 15 s + resolución de nombre con reintentos.
	task.delay(45, function()
		if analyzing and searchGen == failsafeGen then
			searchGen = searchGen + 1   -- invalida el resultado tardío (no pinta encima)
			analyzing = false
			if _G.NXScan then pcall(_G.NXScan.stop) end   -- quita la capa que tapaba el contenido
			statusLabel.Text = "No disponible. Vuelve a intentarlo en un momento."
			unlockTabs()
			NXWin.acabo(false)
			_G.NXRegistro.fallo("failsafe: analyzing liberado por timeout")
		end
	end)

	local okPrep, errPrep = pcall(function()
		for _, t in ipairs(tabs) do
			t.AutoButtonColor = false
			TweenService:Create(t, TweenInfo.new(0.2), { TextTransparency = 0.5 }):Play()
		end
		hideAllSuggestions()
		statusLabel.Text = "Buscando..."
		clearScroll(profileScroll)
		clearScroll(statsScroll)
		clearScroll(itemsScroll)
		clearScroll(analysisScroll)
		cancelAllInfinites()
		if _G.NXOSINT and _G.NXOSINT.reset then pcall(_G.NXOSINT.reset) end
		if _G.NXIntel and _G.NXIntel.reset then pcall(_G.NXIntel.reset) end
		NXWin.startScan()
	end)
	if not okPrep then                                    -- sin animación, pero el análisis sigue
		_G.NXRegistro.fallo("preparando el análisis: " .. tostring(errPrep))
		if _G.NXScan then pcall(_G.NXScan.stop) end
	end

	task.spawn(function()
		-- Se CALCULA el resultado, pero NO se pinta aún: la información aparece
		-- DESPUÉS de que la animación termine y se desvanezca (el usuario lo pidió
		-- así). Aquí solo se decide QUÉ pintar (outData) y con qué estado (outStatus);
		-- los mensajes de progreso ("Buscando…", "Consultando…") sí se ven durante.
		local outData, outStatus = nil, "No disponible."
		local fugasAntes = _G._NXHttp.fugas or 0
		local ok, err = pcall(function()
			local userId = nil
			local asNum = tonumber(input)

			if asNum and soloId then
				userId = math.floor(asNum)
			elseif asNum then
				-- El input es numérico: intentar como UserID directo primero.
				-- Si el validador lo acepta, se prueba contra la API; si la API
				-- devuelve un perfil válido, se usa. Si NO, se trata como USERNAME
				-- (hay cuentas cuyo nombre es un número largo, ej: "12345678905679098").
				local validId = (not Shield.flags.data) or Shield.valid.userId(asNum)
				if validId then
					local probe = apiGet("https://users.roblox.com/v1/users/" .. tostring(math.floor(asNum)))
					if type(probe) == "table" and type(probe.name) == "string" and probe.name ~= "" then
						userId = probe.id or math.floor(asNum)
					end
				end
				-- Si no funcionó como ID, caer al flujo de username abajo.
			end

			if not userId then
				local id, _, errType = getUserIdByName(input)
				if not id then
					if errType == "not_found" then outStatus = "Usuario no encontrado."
					elseif errType == "api_error" then outStatus = "No disponible. Vuelve a intentarlo en un momento."
					else outStatus = "No disponible." end
					return
				end
				userId = id
			end
			if mySearchGen ~= searchGen then return end   -- caducó resolviendo el nombre

			-- CACHÉ CON CADUCIDAD (Shield.TTL): pasado ese tiempo se reconsulta.
			local hit = profileCache[userId]
			if hit and (os.time() - (hit._fetchedAt or 0)) < Shield.TTL then
				-- Las tarjetas que fallaron (false) se reintentan al volver al perfil.
				for _, k in ipairs({ "_itemsCached", "_groupsCached", "_badgesCached", "_namesCached", "_mutualCached" }) do
					if hit[k] == false then hit[k] = nil end
				end
				if (hit._itemsFaltan or 0) > 0 or (hit._itemsCached and #hit._itemsCached > 0 and hit._itemsTotalCached == nil) then
					hit._itemsCached = nil   -- faltaban precios
				end
				if hit._rapCached == false and hit._rapMotivo == "sin_respuesta" then hit._rapCached = nil end
				Shield.run = hit._integrity or Shield.run
				outData = hit
				outStatus = Shield.textoEstado(hit) .. " (caché)"
				return
			end

			statusLabel.Text = "Consultando APIs..."
			-- En paralelo: no frena la petición del perfil.
			if _G._NX_checkProxy then task.spawn(function() pcall(_G._NX_checkProxy) end) end
			local data, motivo = gatherData(userId)
			if not data then
				outStatus = (motivo == "perfil_invalido" or motivo == "sin_respuesta")
					and "No disponible." or "Usuario no encontrado."
			else
				-- Incompleto = no se guarda: volver a buscar reintenta lo que faltó.
				if Shield.completo(data) then setCached(userId, data) end
				outData = data
				outStatus = Shield.textoEstado(data)
				-- Historial de perfiles analizados (solo lo que se analizó BIEN).
				pcall(function()
					if _G.NXPlus and _G.NXPlus.recordar then
						_G.NXPlus.recordar(data.UserId, data.Username, data.DisplayName)
					end
				end)
			end
		end)
		if not ok then
			outData, outStatus = nil, "No disponible."
			_G.NXRegistro.fallo("error en analyze: " .. tostring(err))
		end

		-- Búsqueda caducada: no toca el estado ni la animación de la actual.
		if mySearchGen ~= searchGen then return end
		if (_G._NXHttp.fugas or 0) > fugasAntes then outStatus = outStatus .. " · OPSEC: hubo consultas directas" end
		statusLabel.Text = ""

		-- La info se pinta SOLO cuando la animación ha terminado y desaparecido:
		-- así nunca se dibujan una encima de la otra. `analyzing` se libera aquí
		-- dentro, de modo que la herramienta sigue "ocupada" durante toda la
		-- animación (no se puede lanzar otro análisis a medias).
		local function paint()
			-- Búsqueda obsoleta: NO liberar 'analyzing' (pertenece a la búsqueda nueva
			-- que sigue en curso; liberarlo dejaba lanzar otra a la vez y desbloqueaba tabs).
			if mySearchGen ~= searchGen then return end
			pcall(Shield.emit)
			local renderOk, renderErr = pcall(render, outData)
			if not renderOk then
				_G.NXRegistro.fallo("render error: " .. tostring(renderErr))
			end
			pcall(function() statusLabel.Text = outStatus end)
			analyzing = false
			unlockTabs()
			-- Error solo si no hay perfil que enseñar; un dato suelto que falte no lo es.
			NXWin.acabo(renderOk and outData ~= nil)
		end
		if _G.NXScan then _G.NXScan.finish(paint) else paint() end
	end)
end

track(analyzeBtn.MouseButton1Click:Connect(function() analyze(searchBox.Text) end))
track(searchBox.FocusLost:Connect(function(enter)
	if enter then analyze(searchBox.Text) end
end))

-- (v3.8.2) El auto-dropdown de "perfiles recientes al enfocar" también se retiró
-- con el sistema de sugerencias. Los recientes siguen existiendo en _G.NXPlus.recientes
-- (por si algún día hace falta una lista visible en un sitio que no tape las tabs).

-- ╔══════════════════════════════════════════════════════════════════════╗
-- ║  NX OSINT · huella pública                                            ║
-- ╠══════════════════════════════════════════════════════════════════════╣
-- ║  Traducción al ecosistema de Roblox de tres herramientas clásicas:    ║
-- ║                                                                       ║
-- ║  (La sección Sherlock — DevForum/grupos/catálogo — NO está activa;    ║
-- ║    se retiró. Hoy: Enlaces e Informe; en avanzado, Identificadores,   ║
-- ║    Recolección y Estado por fuente. El estado de la cuenta, nombres   ║
-- ║    y contadores viven en Perfil/Estadísticas: no duplicarlos aquí.)   ║
-- ║  Maigret → recolección profunda: listas completas y cifras totales,   ║
-- ║    no las muestras de 10 que enseña la pestaña Items.                 ║
-- ║  Holehe → Roblox NO expone el correo de NADIE, así que "¿en qué       ║
-- ║    servicios está registrada esta dirección?" se traduce a "¿en qué   ║
-- ║    estado está esta cuenta?", cruzando dos fuentes independientes.    ║
-- ║                                                                       ║
-- ║  REGLA DE LA PESTAÑA: una fuente que no contesta NO es un negativo.   ║
-- ║  Se distingue siempre entre "No encontrado" (la fuente respondió y no ║
-- ║  está) y "No disponible" (la fuente no respondió). Nunca un error.    ║
-- ║                                                                       ║
-- ║  do...end: sus registros se liberan al cerrar y no cuentan contra el  ║
-- ║  límite de 200 locals de Luau del chunk.                              ║
-- ╚══════════════════════════════════════════════════════════════════════╝
do
	if _G.NXOSINT and _G.NXOSINT.stop then pcall(_G.NXOSINT.stop) end

	local page = Instance.new("Frame", content)
	page.Size = UDim2.new(1, 0, 1, 0)
	page.BackgroundTransparency = 1
	page.Visible = false
	local scroll = makeScroll(page)

	local pintadoPara = nil    -- UserId ya dibujado (carga perezosa)
	local gen = 0              -- generación: descarta respuestas de un perfil viejo
	local montando = false     -- true mientras construir() dibuja (sin despliegues)
	local res = {}             -- resultados crudos, para el informe

	-- ── piezas de UI ────────────────────────────────────────────────────────
	local function tarjeta(orden, titulo, subtitulo)
		local card = Instance.new("Frame", scroll)
		card.LayoutOrder = orden
		card.Size = UDim2.new(1, 0, 0, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = C.card
		card.BorderSizePixel = 0
		Instance.new("UICorner", card).CornerRadius = UDim.new(0, 8)
		themed(card, "BackgroundColor3", "card")
		addDepth(card)
		local pad = Instance.new("UIPadding", card)
		pad.PaddingTop = UDim.new(0, 9); pad.PaddingBottom = UDim.new(0, 9)
		pad.PaddingLeft = UDim.new(0, 10); pad.PaddingRight = UDim.new(0, 10)
		local lay = Instance.new("UIListLayout", card)
		lay.Padding = UDim.new(0, 5); lay.SortOrder = Enum.SortOrder.LayoutOrder

		local h = Instance.new("TextLabel", card)
		h.LayoutOrder = 0; h.Size = UDim2.new(1, 0, 0, 20)
		h.BackgroundTransparency = 1
		h.Font = Enum.Font.GothamBold; h.TextSize = 14; h.TextColor3 = C.accent
		h.Text = titulo; h.TextXAlignment = Enum.TextXAlignment.Left
		themed(h, "TextColor3", "titulo")

		if subtitulo then
			local s = Instance.new("TextLabel", card)
			s.LayoutOrder = 1; s.Size = UDim2.new(1, 0, 0, 0)
			s.AutomaticSize = Enum.AutomaticSize.Y
			s.BackgroundTransparency = 1
			s.Font = Enum.Font.Gotham; s.TextSize = 11; s.TextColor3 = C.subtext
			s.Text = subtitulo; s.TextXAlignment = Enum.TextXAlignment.Left
			s.TextWrapped = true
			themed(s, "TextColor3", "subtext")
		end
		return card
	end

	-- Fila etiqueta/valor. Devuelve el label del valor para rellenarlo async.
	local function fila(card, orden, etiqueta)
		local f = Instance.new("Frame", card)
		f.LayoutOrder = orden
		f.Size = UDim2.new(1, 0, 0, 24)
		f.BackgroundTransparency = 1

		local et = Instance.new("TextLabel", f)
		et.Size = UDim2.new(0.4, 0, 1, 0)
		et.BackgroundTransparency = 1
		et.Font = Enum.Font.Gotham; et.TextSize = 12; et.TextColor3 = C.subtext
		et.Text = etiqueta; et.TextXAlignment = Enum.TextXAlignment.Left
		et.TextTruncate = Enum.TextTruncate.AtEnd
		themed(et, "TextColor3", "subtext")

		local v = Instance.new("TextLabel", f)
		v.Size = UDim2.new(0.6, -4, 1, 0)
		v.Position = UDim2.new(0.4, 4, 0, 0)
		v.BackgroundTransparency = 1
		v.Font = Enum.Font.GothamBold; v.TextSize = 12; v.TextColor3 = C.subtext
		v.Text = "Comprobando…"; v.TextXAlignment = Enum.TextXAlignment.Left
		v.TextTruncate = Enum.TextTruncate.AtEnd
		return v
	end

	-- Fila de enlace: título + detalle a la izquierda; "Abrir" y el mismo botón
	-- de copiar de Perfil › Identidad a la derecha.
	local function filaEnlace(parent, orden, titulo, detalle, url)
		local DS = _G.NXDS
		local f = Instance.new("Frame", parent)
		f.LayoutOrder = orden
		f.Size = UDim2.new(1, 0, 0, 40)
		f.BackgroundTransparency = 1

		local function linea(y, alto, txt, fuente, tam, rol)
			local l = Instance.new("TextLabel", f)
			l.Position = UDim2.new(0, 0, 0, y)
			l.Size = UDim2.new(1, -100, 0, alto)
			l.BackgroundTransparency = 1
			l.Font = fuente; l.TextSize = tam; l.TextColor3 = C[rol]
			l.Text = txt; l.TextXAlignment = Enum.TextXAlignment.Left
			l.TextTruncate = Enum.TextTruncate.AtEnd
			themed(l, "TextColor3", rol)
		end
		linea(3, 18, titulo, Enum.Font.GothamMedium, 13, "text")
		linea(21, 15, detalle, Enum.Font.Gotham, 11, "subtext")

		local b = Instance.new("TextButton", f)
		b.AnchorPoint = Vector2.new(1, 0.5)
		b.Position = UDim2.new(1, -34, 0.5, 0)
		b.Size = UDim2.fromOffset(58, 28)
		b.BackgroundColor3 = C.surface
		b.Text = "Abrir"
		b.Font = Enum.Font.GothamMedium; b.TextSize = 11; b.TextColor3 = C.text
		b.BorderSizePixel = 0
		Instance.new("UICorner", b).CornerRadius = DS.corner.sm
		themed(b, "BackgroundColor3", "surface")
		themed(b, "TextColor3", "text")
		b.MouseButton1Click:Connect(function()
			if openURL(url) then
				statusLabel.Text = "Abierto en el navegador."
			else
				local ok = clipboard(url)
				statusLabel.Text = ok and "No se puede abrir directamente. Link copiado."
					or "No se puede abrir ni copiar en este executor."
			end
		end)

		local c = Instance.new("TextButton", f)
		c.AnchorPoint = Vector2.new(1, 0.5)
		c.Position = UDim2.new(1, 0, 0.5, 0)
		c.Size = UDim2.fromOffset(28, 28)
		c.BackgroundColor3 = C.surface; c.BackgroundTransparency = 0.5
		c.BorderSizePixel = 0; c.AutoButtonColor = false; c.Text = ""
		Instance.new("UICorner", c).CornerRadius = DS.corner.sm
		themed(c, "BackgroundColor3", "surface")
		local icono = (_G.NXIcons and _G.NXIcons.copy) or ""
		local marca, prop
		if icono ~= "" then
			marca, prop = Instance.new("ImageLabel", c), "ImageColor3"
			marca.Size = UDim2.fromOffset(16, 16)
			marca.AnchorPoint = Vector2.new(0.5, 0.5)
			marca.Position = UDim2.new(0.5, 0, 0.5, 0)
			marca.BackgroundTransparency = 1
			marca.Image = icono
			marca.ScaleType = Enum.ScaleType.Fit
		else
			marca, prop = c, "TextColor3"
			c.Text = "\226\142\152"; c.Font = Enum.Font.GothamMedium; c.TextSize = DS.text.sm
		end
		marca[prop] = C.subtext
		themed(marca, prop, "subtext")
		c.MouseEnter:Connect(function() marca[prop] = C.text end)
		c.MouseLeave:Connect(function() marca[prop] = C.subtext end)
		c.MouseButton1Click:Connect(function()
			local ok = clipboard(url)
			marca[prop] = ok and C.good or C.bad
			if _G.NXToast then _G.NXToast("copy", ok and ("Copiado: " .. titulo) or "No se pudo copiar") end
			task.delay(1.2, function()
				if marca.Parent then marca[prop] = C.subtext end
			end)
		end)
	end

	-- Bloque que llega tarde: se llena cerrado y se despliega sin salto.
	local function bloqueAsync(card, orden, llenar)
		local caja = Instance.new("Frame", card)
		caja.LayoutOrder = orden
		caja.Size = UDim2.new(1, 0, 0, 0)
		caja.AutomaticSize = Enum.AutomaticSize.Y
		caja.BackgroundTransparency = 1
		local lay = Instance.new("UIListLayout", caja)
		lay.Padding = UDim.new(0, 5); lay.SortOrder = Enum.SortOrder.LayoutOrder
		llenar(caja)
		if montando then return end   -- dato ya disponible: sale con la tarjeta
		local abrir = _G.NXSmoothReveal(caja, 0)
		task.wait()
		if caja.Parent then abrir(true, true) end
	end

	local function miles(n)
		local t = string.format("%d", n):reverse():gsub("(%d%d%d)", "%1."):reverse()
		return (t:gsub("^%.", ""))
	end

	-- Experiencias públicas, todas las páginas (tope 10 × 50). Una sola petición
	-- compartida por perfil. cb(lista|nil, parcial, httpStatus).
	local function conJuegos(data, cb)
		if data._juegos then task.spawn(cb, data._juegos, data._juegosParcial); return end
		if data._juegosEspera then table.insert(data._juegosEspera, cb); return end
		data._juegosEspera = { cb }
		task.spawn(function()
			local lista, cur, parcial, st = nil, nil, false, nil
			pcall(function()
				for pag = 1, 10 do
					local d
					if pag == 1 and data._juegosPag1 then
						d, st = data._juegosPag1, 200
					else
						d, st = apiGet("https://games.roblox.com/v2/users/" .. data.UserId
							.. "/games?accessFilter=Public&limit=50&sortOrder=Desc"
							.. (cur and ("&cursor=" .. cur) or ""))
					end
					if type(d) ~= "table" or type(d.data) ~= "table" then
						parcial = lista ~= nil
						break
					end
					lista = lista or {}
					for _, g in ipairs(d.data) do lista[#lista + 1] = g end
					cur = d.nextPageCursor
					if type(cur) ~= "string" or cur == "" then break end
					if pag == 10 then parcial = true end
				end
			end)
			if lista then
				table.sort(lista, function(a, b)
					return (tonumber(a.placeVisits or 0) or 0) > (tonumber(b.placeVisits or 0) or 0)
				end)
			end
			-- Solo se guarda lo completo: un fallo se reintenta al reabrir.
			if lista and not parcial then
				data._juegos, data._juegosParcial, data._juegosPag1 = lista, false, nil
			end
			local espera = data._juegosEspera or {}
			data._juegosEspera = nil
			for _, fn in ipairs(espera) do task.spawn(fn, lista, parcial, st) end
		end)
	end

	local function urlJuego(g)
		local id = type(g.rootPlace) == "table" and tonumber(g.rootPlace.id or nil)
		return id and string.format("https://www.roblox.com/games/%d", id) or nil
	end

	-- Estados. "nd" (no disponible) NUNCA se pinta como negativo: una fuente
	-- caída no es prueba de ausencia, y esa diferencia es el 90% del valor de
	-- una herramienta OSINT honesta.
	local function marcar(lbl, clave, texto)
		if not lbl or not lbl.Parent then return end
		if clave == "si" then
			lbl.Text = texto or "Presente";      lbl.TextColor3 = C.good
		elseif clave == "no" then
			lbl.Text = texto or "No encontrado"; lbl.TextColor3 = C.subtext
		else
			lbl.Text = texto or "No disponible"; lbl.TextColor3 = C.warn
		end
	end

	-- Lanza una comprobación en paralelo y la escribe en su fila cuando llega.
	-- El guardia de generación evita que la respuesta de un perfil anterior
	-- pinte encima del que estás viendo ahora.
	local function comprobar(miGen, lbl, clave, fn)
		task.spawn(function()
			local ok, estado, texto, crudo = pcall(fn)
			if not ok then estado, texto = "nd", nil end
			if miGen ~= gen then return end
			res[clave] = { estado = estado, texto = texto, datos = crudo }
			marcar(lbl, estado, texto)
		end)
	end

	-- ── construcción de la pestaña ──────────────────────────────────────────
	local function construir()
		local data = currentData
		clearScroll(scroll)
		res = {}
		gen = gen + 1
		local miGen = gen

		if not data then
			pintadoPara = nil
			local vacio = Instance.new("TextLabel", scroll)
			vacio.LayoutOrder = 0
			vacio.Size = UDim2.new(1, -4, 0, 40)
			vacio.BackgroundTransparency = 1
			vacio.Font = Enum.Font.Gotham; vacio.TextSize = 12; vacio.TextColor3 = C.subtext
			vacio.Text = "Analiza un perfil para ver su huella pública."
			vacio.TextXAlignment = Enum.TextXAlignment.Left
			themed(vacio, "TextColor3", "subtext")
			return
		end

		montando = true
		pintadoPara = data.UserId
		local uid  = data.UserId
		local user = tostring(data.Username or "")

		-- ── 1) ENLACES ─────────────────────────────────────────────────────
		-- Solo URLs formadas con IDs que devolvió la API. Sin ID no hay fila.
		local enlaces = {}
		local cLin = tarjeta(0, "Enlaces", "Páginas públicas asociadas a esta cuenta.")
		local function enlace(parent, orden, titulo, url, soloInforme)
			enlaces[#enlaces + 1] = titulo .. (soloInforme or "") .. ": " .. url
			filaEnlace(parent, orden, titulo, (url:gsub("^https://", "")), url)
		end
		enlace(cLin, 2, "Perfil de Roblox", data.ProfileUrl)
		enlace(cLin, 3, "Rolimon's", "https://www.rolimons.com/player/" .. tostring(uid))
		local grupo = type(data.PrimaryGroup) == "table" and data.PrimaryGroup.group or nil
		if type(grupo) == "table" and tonumber(grupo.id or nil) then
			enlace(cLin, 4, "Grupo principal",
				string.format("https://www.roblox.com/communities/%d", grupo.id), " · " .. tostring(grupo.name or "?"))
		end
		conJuegos(data, function(lista, parcial)
			if miGen ~= gen or not cLin.Parent or not lista or not lista[1] then return end
			local url = urlJuego(lista[1])
			if not url then return end
			bloqueAsync(cLin, 5, function(caja)
				enlace(caja, 1, (parcial and "Más visitada (lista parcial) · " or "Más visitada · ")
					.. tostring(lista[1].name or "?"), url)
			end)
		end)

		-- Nombres previos: solo para el informe (la lista se ve en Análisis).
		if _G.NXPlus and type(_G.NXPlus.nombres) == "function" then
			_G.NXPlus.nombres(data, function(lista)
				if miGen == gen then res.nombres = { datos = lista } end
			end)
		end

		if Shield.adv() then
			-- ── 2) IDENTIFICADORES TÉCNICOS ────────────────────────────────
			local cTec = tarjeta(1, "Identificadores técnicos",
				"Valores crudos de la API, sin interpretar. Útiles para pivotar.")
			local function crudo(o, et, val)
				local lbl = fila(cTec, o, et)
				if val == nil or val == "" then marcar(lbl, "nd"); return end
				marcar(lbl, "si", tostring(val))
				lbl.TextColor3 = C.text
				themed(lbl, "TextColor3", "text")
			end
			crudo(2, "Presencia (tipo)", data.PresenceType and (tostring(data.PresenceType)
				.. " · 0 offline / 1 web / 2 juego / 3 studio") or nil)
			crudo(3, "PlaceId en curso", data.PresencePlace)
			if grupo then
				crudo(4, "ID grupo primario", grupo.id)
			end

			-- ── 3) RECOLECCIÓN PROFUNDA ────────────────────────────────────
			local cRec = tarjeta(2, "Recolección profunda",
				"Listas completas. Fechas y visitas tal como las da Roblox.")

			-- Un total exacto ya está en Estadísticas: aquí solo se cuenta si falta o es "N+".
			if tonumber(data.Badges) then res.badgesTotal = { texto = tostring(data.Badges) }
			else comprobar(miGen, fila(cRec, 2, "Badges (total)"), "badgesTotal", function()
				if data._badgesSinPermiso then return "nd", "Roblox exige iniciar sesión" end
				-- Pagina con cursor hasta 10 páginas (1000 badges).
				local n, cur = 0, nil
				for _ = 1, 10 do
					local u = "https://badges.roblox.com/v1/users/" .. uid .. "/badges?limit=100&sortOrder=Asc"
						.. (cur and ("&cursor=" .. cur) or "")
					local d, st = apiGet(u)
					if not d or type(d.data) ~= "table" then
						if n > 0 then return "nd", n .. "+ (paginación cortada)" end
						st = tonumber(st)
						if st == 401 or st == 403 then return "nd", "Roblox exige iniciar sesión" end
						return "nd", st and ("No disponible (HTTP " .. st .. ")") or "No disponible"
					end
					n = n + #d.data
					cur = d.nextPageCursor
					if not cur or cur == "" then return (n > 0) and "si" or "no", tostring(n) end
				end
				return "si", n .. "+ (límite 1000)"
			end) end

			local lExp = not tonumber(data.CreatedGames) and fila(cRec, 3, "Experiencias públicas") or nil
			local lVis = fila(cRec, 4, "Visitas sumadas")
			local lAct = fila(cRec, 5, "Última actualización")
			conJuegos(data, function(lista, parcial, st)
				if miGen ~= gen or not cRec.Parent then return end
				if not lista then
					local motivo = tonumber(st) and ("No disponible (HTTP " .. tonumber(st) .. ")") or "No disponible"
					marcar(lExp, "nd", motivo); marcar(lVis, "nd", motivo); marcar(lAct, "nd", motivo)
					res.juegos = { texto = motivo }
					return
				end
				if #lista == 0 then
					marcar(lExp, "no", "Ninguna"); marcar(lVis, "no", "—"); marcar(lAct, "no", "—")
					res.juegos = { texto = "ninguna" }
					return
				end
				local suma, ultima = 0, ""
				for _, g in ipairs(lista) do
					suma = suma + (tonumber(g.placeVisits or 0) or 0)
					local up = type(g.updated) == "string" and g.updated:sub(1, 10) or ""
					if up > ultima then ultima = up end
				end
				local cola = parcial and "+ (lista parcial)" or ""
				marcar(lExp, parcial and "nd" or "si", #lista .. cola)
				marcar(lVis, parcial and "nd" or "si", miles(suma) .. cola)
				marcar(lAct, ultima ~= "" and "si" or "nd", ultima ~= "" and ultima or nil)
				res.juegos = { texto = #lista .. cola .. " · " .. lVis.Text .. " visitas · act. " .. lAct.Text, datos = lista }

				bloqueAsync(cRec, 6, function(caja)
					for i = 1, math.min(#lista, 5) do
						local g = lista[i]
						local url = urlJuego(g)
						if url then
							filaEnlace(caja, i, tostring(g.name or "?"),
								miles(tonumber(g.placeVisits or 0) or 0) .. " visitas · creada "
								.. (type(g.created) == "string" and g.created:sub(1, 10) or "?") .. " · act. "
								.. (type(g.updated) == "string" and g.updated:sub(1, 10) or "?"), url)
						end
					end
				end)
			end)

			-- ── 4) ESTADO POR FUENTE ───────────────────────────────────────
			local cFue = tarjeta(3, "Estado por fuente",
				"Última respuesta de cada API para esta cuenta: código HTTP y hora.")
			local U = tostring(uid)
			local fuentes = {
				{ "Perfil base",      "https://users.roblox.com/v1/users/" .. U },
				{ "Perfil moderno",   "https://apis.roblox.com/user-profile-api/v1/user/profiles/get-profiles#" .. U },
				{ "Nombres previos",  "https://users.roblox.com/v1/users/" .. U .. "/username-history" },
				{ "Presencia",        "https://presence.roblox.com/v1/presence/users#" .. U },
				{ "Amigos",           "https://friends.roblox.com/v1/users/" .. U .. "/friends/count" },
				{ "Seguidores",       "https://friends.roblox.com/v1/users/" .. U .. "/followers/count" },
				{ "Siguiendo",        "https://friends.roblox.com/v1/users/" .. U .. "/followings/count" },
				{ "Grupos",           "https://groups.roblox.com/v1/users/" .. U .. "/groups/roles" },
				{ "Grupo primario",   "https://groups.roblox.com/v1/users/" .. U .. "/groups/primary/role" },
				{ "Badges",           "https://badges.roblox.com/v1/users/" .. U .. "/badges" },
				{ "Favoritos",        "https://games.roblox.com/v2/users/" .. U .. "/favorite/games" },
				{ "Experiencias",     "https://games.roblox.com/v2/users/" .. U .. "/games" },
				{ "Limiteds",         "https://inventory.roblox.com/v1/users/" .. U .. "/assets/collectibles" },
			}
			local lFue = {}
			for i, f in ipairs(fuentes) do lFue[i] = fila(cFue, i + 1, f[1]) end
			local function pintarFuentes()
				local out = {}
				for i, f in ipairs(fuentes) do
					local r = Shield.http[f[2]]
					if not r then
						marcar(lFue[i], "no", "Sin consultar en esta sesión")
					else
						local hora = " · " .. os.date("%H:%M:%S", r.at)
						if r.err then marcar(lFue[i], "nd", r.err .. hora)
						elseif r.code and r.code >= 200 and r.code < 300 then
							marcar(lFue[i], "si", r.code .. hora)
						elseif r.code == 401 or r.code == 403 then
							marcar(lFue[i], "nd", r.code .. " · sin permiso" .. hora)
						elseif r.code == 429 then
							marcar(lFue[i], "nd", "429 · límite de peticiones" .. hora)
						else
							marcar(lFue[i], "nd", (r.code and tostring(r.code) or "Sin respuesta") .. hora)
						end
					end
					out[i] = f[1] .. ": " .. lFue[i].Text
				end
				res.fuentes = out
			end
			pintarFuentes()
			-- Badges, experiencias y limiteds pueden seguir en vuelo: se refresca
			-- unas pocas veces y se detiene (no queda ningún bucle vivo).
			task.spawn(function()
				for _ = 1, 10 do
					task.wait(1.5)
					if miGen ~= gen or not cFue.Parent then return end
					pintarFuentes()
				end
			end)
		end

		montando = false
		-- ── 5) INFORME ─────────────────────────────────────────────────────
		local cInf = tarjeta(4, "Informe",
			"Copia a texto el estado de la cuenta, los nombres previos y lo que hay en esta pestaña.")
		local btn = Instance.new("TextButton", cInf)
		btn.LayoutOrder = 2
		btn.Size = UDim2.new(1, 0, 0, 28)
		btn.BackgroundColor3 = C.accent
		btn.Text = "Copiar informe"
		btn.Font = Enum.Font.GothamBold; btn.TextSize = 12; btn.TextColor3 = C.onAccent
		btn.BorderSizePixel = 0
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
		themed(btn, "BackgroundColor3", "accent")
		themed(btn, "TextColor3", "onAccent")
		btn.MouseButton1Click:Connect(function()
			local l = {}
			l[#l + 1] = "HUELLA PUBLICA · " .. tostring(data.Username)
				.. " (UserId " .. tostring(uid) .. ")"
			l[#l + 1] = ""
			l[#l + 1] = "ESTADO DE LA CUENTA"
			-- Solo lo que se sabe: lo que falta no ocupa línea.
			local est = (data.Banned == "Sí" and "Baneada") or (data.IsDeleted == true and "Borrada")
				or (data.IsDeleted == false and "Activa") or (data.Banned == "No" and "Sin baneo") or nil
			if est then l[#l + 1] = "  estado: " .. est end
			if data.VerifiedApi ~= nil and data.VerifiedApi ~= (data.Verified == "Sí") then
				l[#l + 1] = "  insignia verificada: las dos fuentes no coinciden"
			elseif data.Verified ~= "No disponible" then
				l[#l + 1] = "  insignia verificada: " .. tostring(data.Verified)
			end
			if data.Presence then l[#l + 1] = "  actividad: " .. data.Presence end
			local nm = res.nombres and res.nombres.datos
			if nm then
				l[#l + 1] = "  nombres previos: " .. ((#nm > 0) and table.concat(nm, ", ") or "ninguno visible")
			end
			l[#l + 1] = "  nombre visible: " .. tostring(data.DisplayName)
				.. ((tostring(data.DisplayName):lower() ~= tostring(data.Username):lower())
					and " (distinto del @usuario)" or " (igual al @usuario)")
			if data.Created ~= "No disponible" then
				l[#l + 1] = "  creada: " .. tostring(data.Created) .. " (" .. tostring(data.AccountAge) .. ")"
			end
			local red = {}
			if data.Friends ~= nil then red[#red + 1] = tostring(data.Friends) .. " amigos" end
			if data.Followers ~= nil then red[#red + 1] = tostring(data.Followers) .. " seguidores" end
			if data.Following ~= nil then red[#red + 1] = "sigue a " .. tostring(data.Following) end
			if #red > 0 then l[#l + 1] = "  red: " .. table.concat(red, ", ") end
			l[#l + 1] = ""
			l[#l + 1] = "ENLACES"
			for _, e in ipairs(enlaces) do l[#l + 1] = "  " .. e end
			if Shield.adv() then
				-- Pendiente ≠ ausente: si la consulta sigue en vuelo se dice.
				local function v(k) return res[k] and tostring(res[k].texto or "No disponible") or "Comprobando" end
				l[#l + 1] = ""
				l[#l + 1] = "RECOLECCION"
				l[#l + 1] = "  badges: " .. v("badgesTotal")
				l[#l + 1] = "  experiencias: " .. v("juegos")
				for i, g in ipairs(res.juegos and res.juegos.datos or {}) do
					if i > 5 then break end
					l[#l + 1] = "    " .. tostring(g.name) .. " · " .. miles(tonumber(g.placeVisits or 0) or 0)
						.. " visitas · " .. tostring(urlJuego(g) or "sin enlace")
				end
				l[#l + 1] = ""
				l[#l + 1] = "FUENTES"
				for _, f in ipairs(res.fuentes or {}) do l[#l + 1] = "  " .. f end
			end
			clipboard(table.concat(l, "\n"))
			statusLabel.Text = "Informe copiado."
			btn.Text = "Copiado"
			task.delay(1.2, function()
				if btn and btn.Parent then btn.Text = "Copiar informe" end
			end)
		end)
	end

	-- Carga perezosa: la pestaña solo pide datos cuando la abres, y solo si el
	-- perfil cambió desde la última vez. Sin esto, cada análisis dispararía 6
	-- peticiones más contra endpoints que ya van justos de rate limit.
	local function alMostrar()
		local uid = currentData and currentData.UserId or nil
		if uid == pintadoPara and (uid ~= nil or pintadoPara ~= nil) then return end
		construir()
	end

	_G.NXOSINT = {
		page  = page,
		onShow = alMostrar,
		-- render() la llama al cargar otro perfil: invalida lo pintado y corta
		-- las respuestas en vuelo del perfil anterior.
		reset = function()
			gen = gen + 1
			pintadoPara = nil
			if page.Visible then construir() end
		end,
		stop = function() gen = gen + 1 end,
	}
end

createTab("Perfil", profilePage)
createTab("Estadísticas", statsPage)
createTab("Items", itemsPage)
createTab("Análisis", analysisPage)
createTab("Huella", _G.NXOSINT.page, _G.NXOSINT.onShow)
createTab("Ajustes", settingsPage)

-- ====================== PUENTE PÚBLICO (lo usa la Lista de Jugadores) ======================
-- Expone una forma de "analizar a alguien" desde OTRO script (la lista de
-- nombres pegada más abajo). Le pasas un usuario o UserId, y esto:
--   1) muestra la ventana del Analyzer (por si estaba oculta),
--   2) salta a la pestaña "Perfil",
--   3) escribe el nombre en el buscador y lanza el análisis.
-- Va envuelto en pcall: si algo no está listo, no rompe nada.
_G.NXAnalyze = function(input, source)
	input = tostring(input or ""):gsub("%s", "")
	if input == "" then return end
	pcall(function()
		setHidden(false)            -- por si estaba en modo discreto
		if source ~= "lista" then
			searchBox.Text = input
		end
		showPage(profilePage)       -- ir a Perfil (ya pinta la pestaña activa)
	end)
	analyze(input, source == "quick")   -- "quick" siempre trae un UserId
end

-- ====================== ANÁLISIS RÁPIDO: tecla (R por defecto) → persona más cercana ======================
-- Se apaga y se configura en Ajustes (store.quickAnalyze / analyzeKey / analyzeNotify).
do
	local function posicion(plr)
		local ok, p = pcall(function() return plr.Character:GetPivot().Position end)
		return ok and p or nil
	end
	local function masCercano()
		local cam = workspace.CurrentCamera
		local yo = posicion(player) or (cam and cam.CFrame.Position)
		if not yo then return nil end
		local mejor, dist
		for _, plr in ipairs(Players:GetPlayers()) do
			local p = plr ~= player and posicion(plr)
			if p then
				local d = (p - yo).Magnitude
				if not dist or d < dist then mejor, dist = plr, d end
			end
		end
		return mejor
	end
	local function aviso(plr, texto)                      -- nil si está desactivado en Ajustes
		if store.analyzeNotify == false then return nil end
		return _G.NXBienvenida.progreso(plr, texto)
	end
	track(UserInputService.InputBegan:Connect(function(input, processed)
		if store.quickAnalyze == false then return end
		if input.KeyCode ~= NXWin.teclaAnalisis() or processed or NXWin.capturando then return end
		if UserInputService:GetFocusedTextBox() or _G.NXEntrada.activa or _G.NXEntrada.cerrando then return end
		if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl) then return end
		if NXWin.analyzing then return end                -- ya se está viendo el que hay en curso
		local plr = masCercano()
		if not plr then
			local texto = "No one nearby to analyze"
			local a = aviso(player, texto)
			if a then a.terminar(false, texto) end
			return
		end
		local a = aviso(plr)
		NXWin.avance = a and a.avanzar
		NXWin.alTerminar = function(bien) if a then a.terminar(bien) end end
		_G.NXAnalyze(tostring(plr.UserId), "quick")
		if not NXWin.analyzing then NXWin.acabo(false) end   -- no llegó a empezar
	end))
end

-- ====================== QUICK ANALYZE (menú del juego al pulsar un jugador) ======================
-- Integra un botón "Analizar" en el menú propio del juego
-- (PlayerGui.click_the_player.display.bg.profile.list) y lo ordena:
--   info · Clone avatar · Analizar · Grab (sin la columna "Grab") · Volume.
-- No toca remotes ni scripts del juego: sus botones siguen funcionando igual.
-- El UserId sale de display.player_info (NumberValue) o, si falla, de la
-- miniatura del avatar (rbxthumb://...id=N). Todo se revierte al cerrar.
do
	local Q = { conns = {}, applied = {} }
	local function qc(c) Q.conns[#Q.conns + 1] = c; return c end

	local function targetId(display)
		local pi = display:FindFirstChild("player_info")
		local id = pi and tonumber(pi.Value)
		if id and id > 0 then return math.floor(id) end
		local ok, img = pcall(function()
			return display.bg.profile.list.info.avatar.Image
		end)
		id = ok and tonumber(tostring(img):match("[?&]id=(%d+)"))
		return id
	end

	-- ── Un solo jugador en toda la cabecera ─────────────────────────────
	-- El juego rellena nombre y foto por separado y a veces tarde: se veían datos del
	-- jugador anterior. Todo sale del mismo UserId que usa "Analizar" (player_info).
	local function cabeceras(display, st)                 -- la real y, si está abriéndose, su copia
		local t = { display.bg.profile.list:FindFirstChild("info") }
		local marco = display.bg.Visible and st.copia and st.copia:FindFirstChild("marco")
		for _, c in ipairs(marco and marco:GetChildren() or {}) do
			t[#t + 1] = c:FindFirstChild("info")
		end
		return t
	end
	function Q.sincronizar(display, st)
		local id = targetId(display)
		if not id then return end
		local plr = Players:GetPlayerByUserId(id)
		local nueva = st.fotoId ~= id
		st.fotoId = id
		if nueva then st.fotoLista = false end
		for _, info in ipairs(cabeceras(display, st)) do
			local nm, us, av = info:FindFirstChild("name"), info:FindFirstChild("nx_q_usuario"), info:FindFirstChild("avatar")
			if plr then
				local n = plr.DisplayName ~= "" and plr.DisplayName or plr.Name
				if nm and nm.Text ~= n then nm.Text = n end
				if us then us.Text = "@" .. plr.Name end
			end
			if av then
				if tonumber(av.Image:match("[?&]id=(%d+)")) ~= id then
					av.Image = ("rbxthumb://type=Avatar&id=%d&w=420&h=420"):format(id)
				end
				st.fotoT = st.fotoT or av.ImageTransparency
				av.ImageTransparency = st.fotoLista and st.fotoT or 1
			end
		end
		if not nueva then return end
		-- La foto se ve cuando ya es la suya (3 s como mucho); mientras, el marco vacío.
		task.spawn(function()
			local t0 = os.clock()
			repeat
				task.wait()
				if st.fotoId ~= id or not display.Parent then return end
				local info = cabeceras(display, st)[1]
				local av = info and info:FindFirstChild("avatar")
			until not av or av.IsLoaded or os.clock() - t0 > 3
			st.fotoLista = true
			pcall(Q.sincronizar, display, st)
		end)
	end

	local function apply(display)
		local list = display:FindFirstChild("bg") and display.bg:FindFirstChild("profile")
			and display.bg.profile:FindFirstChild("list")
		if not list then return end
		local info, clone = list:FindFirstChild("info"), list:FindFirstChild("clone_avatar")
		local grab, volume = list:FindFirstChild("grab"), list:FindFirstChild("volume")
		if not clone then return end
		local st = Q.applied[display]
		if st and st.btnFrame and st.btnFrame.Parent then
			-- Ya aplicado: solo re-imponer la columna oculta por si el juego la reseteó.
			if st.title then st.title.Visible = false end
			if Q.skin then pcall(Q.skin, display, st) end
			return
		end
		st = { lo = {} }
		Q.applied[display] = st

		-- Orden explícito (antes todos tenían LayoutOrder 0).
		local orden = { info, clone, nil, grab, volume }
		for i, f in pairs(orden) do
			if f then st.lo[f] = f.LayoutOrder; f.LayoutOrder = i end
		end

		-- Columna "Grab": se oculta el título y la lista ocupa todo el ancho.
		local gbg = grab and grab:FindFirstChild("bg")
		local title = gbg and gbg:FindFirstChild("title")
		local glist = gbg and gbg:FindFirstChild("list")
		if title and glist then
			st.title, st.titleVis = title, title.Visible
			st.glist, st.gSize, st.gPos = glist, glist.Size, glist.Position
			title.Visible = false
			glist.Position = UDim2.new(0, 0, glist.Position.Y.Scale, glist.Position.Y.Offset)
			glist.Size = UDim2.new(1, 0, glist.Size.Y.Scale, glist.Size.Y.Offset)
		end

		-- Botón "Analizar": copia del contenedor de "Clone avatar" para heredar
		-- exactamente el estilo del juego. Se quitan scripts que pudiera traer.
		local f = clone:Clone()
		for _, d in ipairs(f:GetDescendants()) do
			if d:IsA("LuaSourceContainer") then d:Destroy() end
		end
		f.Name = "nx_analyze"
		f.LayoutOrder = 3
		local btn = f:FindFirstChild("activate")
		if not (btn and btn:IsA("GuiButton")) then f:Destroy(); return end
		btn.Text = "Analizar"
		f.Parent = list
		st.btnFrame = f
		qc(btn.Activated:Connect(function()
			local id = targetId(display)
			if not id then
				if _G.NXToast then pcall(_G.NXToast, "shield", "No se pudo leer el UserId del jugador.") end
				return
			end
			if NXWin.analyzing then
				if _G.NXToast then pcall(_G.NXToast, "shield", "Ya hay un análisis en curso.") end
				return
			end
			pcall(function() gui.Enabled = true end)
			_G.NXAnalyze(tostring(id), "quick")
		end))
		pcall(Q.skin, display, st)
	end

	-- ── Skin: adapta el menú del juego al tema del Analyzer ─────────────
	-- Solo cambia apariencia (colores, fuente, tamaño de texto, esquinas, borde).
	-- Cada propiedad original se guarda y se restaura al cerrar el Analyzer.
	-- Lo añadido lleva el nombre "nx_q" para poder retirarlo limpio.
	local PROPS = { "BackgroundColor3", "BackgroundTransparency", "BorderSizePixel",
		"TextColor3", "Font", "TextSize", "TextScaled", "ScrollBarThickness", "ScrollBarImageColor3",
		"Size", "Position", "AnchorPoint", "CanvasSize", "AutomaticCanvasSize",
		"TextWrapped", "TextTruncate", "TextXAlignment", "ScrollingEnabled",
		"TextTransparency", "TextStrokeTransparency" }
	local function save(st, inst)
		st.orig = st.orig or {}
		if st.orig[inst] then return end
		local o = {}
		for _, k in ipairs(PROPS) do
			local ok, v = pcall(function() return inst[k] end)
			if ok then o[k] = v end
		end
		st.orig[inst] = o
	end
	local function setp(st, inst, k, v)
		if not inst then return end
		save(st, inst)
		pcall(function() inst[k] = v end)
	end
	local function addOnce(inst, class, props)
		local e = inst:FindFirstChild("nx_q_" .. class)
		if not e then
			e = Instance.new(class)
			e.Name = "nx_q_" .. class
			e.Parent = inst
		end
		for k, v in pairs(props) do pcall(function() e[k] = v end) end
		return e
	end
	local function addNamed(inst, nombre, class, props)
		local e = inst:FindFirstChild("nx_q_" .. nombre)
		if not e then
			e = Instance.new(class)
			e.Name = "nx_q_" .. nombre
			e.Parent = inst
		end
		for k, v in pairs(props) do pcall(function() e[k] = v end) end
		return e
	end
	local function isGlow()
		return THEMES[store.theme] and THEMES[store.theme]._glow or false
	end
	-- Hover suave: 'dentro' y 'fuera' devuelven las propiedades con el tema actual.
	local function hover(st, boton, inst, dentro, fuera)
		st.hov = st.hov or {}
		if st.hov[boton] then return end
		st.hov[boton] = true
		local info = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		qc(boton.MouseEnter:Connect(function() motionTween(inst, info, dentro()) end))
		qc(boton.MouseLeave:Connect(function() motionTween(inst, info, fuera()) end))
	end

	-- ── Entrada y salida ────────────────────────────────────────────────
	-- El menú es del juego: sus piezas no se mueven ni cambian de padre. Se anima una
	-- COPIA visual (sin scripts) y el menú real aparece al terminar.
	function Q.mostrar(st)
		for inst in pairs(st.ocultas or {}) do pcall(function() inst.Visible = true end) end
		st.ocultas = nil
	end
	function Q.quitarCopia(st)
		if st.copia then st.copia:Destroy(); st.copia = nil end
	end
	local PIEZAS = { "nx_q_sombra", "list", "exit" }
	local function copiar(display, st)
		local profile = display.bg.profile
		local sg = Instance.new("ScreenGui")
		st.copia = sg
		sg.Name = "MenuCopia"
		sg.ResetOnSpawn = false
		sg.IgnoreGuiInset = display.IgnoreGuiInset
		pcall(function() sg.ScreenInsets = display.ScreenInsets end)
		sg.ZIndexBehavior = display.ZIndexBehavior
		sg.DisplayOrder = display.DisplayOrder + 1
		local marco = Instance.new("CanvasGroup", sg)
		marco.Name = "marco"
		marco.AnchorPoint = Vector2.new(0.5, 0.5)
		marco.Position = UDim2.fromScale(0.5, 0.5)
		marco.Size = UDim2.fromScale(1, 1)
		marco.BackgroundTransparency = 1
		marco.Interactable = false
		Instance.new("UIScale", marco).Name = "escala"
		for _, n in ipairs(PIEZAS) do
			local o = profile:FindFirstChild(n)
			if o and o.Visible or o and st.ocultas and st.ocultas[o] then
				local tam = o.AbsoluteSize
				if tam.X > 0 and tam.Y > 0 then
					local c = o:Clone()
					for _, d in ipairs(c:GetDescendants()) do
						if d:IsA("LuaSourceContainer") or d:IsA("UIDragDetector") then d:Destroy() end
					end
					local centro = o.AbsolutePosition - display.AbsolutePosition + tam / 2
					c.Name = "pieza"
					c.AnchorPoint = Vector2.new(0.5, 0.5)
					c.Position = UDim2.fromOffset(centro.X, centro.Y)
					c.Size = UDim2.fromOffset(tam.X, tam.Y)
					c.Visible = true
					c.Parent = marco
				end
			end
		end
		sg.Parent = playerGui
		return marco
	end
	function Q.animar(display, st, abrir)
		st.turno = (st.turno or 0) + 1
		local mio = st.turno
		-- Jugador pulsado hace un momento; el juego puede tardar en ponerlo en el menú.
		local pulsado = abrir and Q.pulsado and os.clock() - Q.pulsado.t < 1 and Q.pulsado.id
		local tarde = pulsado and targetId(display) ~= pulsado
		if not ANIM.enabled and not tarde then Q.mostrar(st); Q.quitarCopia(st); return end
		if abrir then
			Q.quitarCopia(st)
			st.ocultas = st.ocultas or {}
			for _, n in ipairs(PIEZAS) do
				local o = display.bg.profile:FindFirstChild(n)
				if o and o.Visible then st.ocultas[o] = true; o.Visible = false end
			end
			task.spawn(function()
				task.wait(); task.wait()                  -- el juego termina de poner nombre y avatar
				local t0 = os.clock()
				while pulsado and targetId(display) ~= pulsado and st.turno == mio and os.clock() - t0 < 0.6 do task.wait() end
				if st.turno ~= mio then return end
				pcall(Q.skin, display, st)
				if not ANIM.enabled then Q.mostrar(st); return end
				local ok, marco = pcall(copiar, display, st)
				if ok then
					marco.GroupTransparency = 1
					marco.escala.Scale = 0.94
					marco.Position = UDim2.new(0.5, 0, 0.5, 18)
					local info = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
					motionTween(marco, info, { GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.5) })
					motionTween(marco.escala, info, { Scale = 1 })
					task.wait(0.33)
					if st.turno ~= mio then return end
				end
				Q.mostrar(st)
				task.wait()                               -- el real ya está dibujado debajo
				if st.turno == mio then Q.quitarCopia(st) end
			end)
			return
		end
		-- Cierre: el juego ya ocultó el menú; se despide la copia.
		local marco = st.copia and st.copia:FindFirstChild("marco")
		if not marco then
			if st.ocultas then Q.mostrar(st); return end  -- se cerró antes de llegar a verse
			local ok, m = pcall(copiar, display, st)
			if not ok then Q.quitarCopia(st); return end
			marco = m
		end
		Q.mostrar(st)
		local info = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		motionTween(marco, info, { GroupTransparency = 1, Position = UDim2.new(0.5, 0, 0.5, 12) })
		motionTween(marco.escala, info, { Scale = 0.96 })
		task.delay(0.24, function() if st.turno == mio then Q.quitarCopia(st) end end)
	end

	-- Oculta el texto al momento y lo mantiene oculto si el juego lo repinta.
	function Q.sinTexto(st, t)
		st.mudos = st.mudos or {}
		for _, k in ipairs({ "TextTransparency", "TextStrokeTransparency" }) do
			setp(st, t, k, 1)
			if not st.mudos[t] then
				qc(t:GetPropertyChangedSignal(k):Connect(function()
					if t[k] ~= 1 then t[k] = 1 end
				end))
			end
		end
		st.mudos[t] = true
	end

	-- El tirador del juego llena la pista; el nuestro es 8 px más bajo y ese hueco
	-- le permitía moverse en vertical. Se arrastra solo en X (que fija el volumen).
	function Q.soloHorizontal(st, knob)
		if st.knob == knob then return end
		st.knob = knob
		local det = knob:FindFirstChildOfClass("UIDragDetector")
		if det then
			pcall(function()
				local estilo, eje = det.DragStyle, det.DragAxis
				st.soltarEje = function() det.DragStyle = estilo; det.DragAxis = eje end
				det.DragStyle = Enum.UIDragDetectorDragStyle.TranslateLine
				det.DragAxis = Vector2.new(1, 0)
			end)
		end
		-- Respaldo: si algo cambia la Y, vuelve a su sitio sin tocar la X.
		qc(knob:GetPropertyChangedSignal("Position"):Connect(function()
			local p = knob.Position
			if p.Y.Scale ~= 0 or p.Y.Offset ~= 4 then
				knob.Position = UDim2.new(p.X.Scale, p.X.Offset, 0, 4)
			end
		end))
	end

	function Q.skin(display, st)
		local profile = display.bg.profile
		local list = profile.list
		local glow = isGlow()
		local DSx = _G.NXDS
		-- Medidas compactas (rejilla de 4 px). Todo en Offset: tamaño fijo y
		-- legible en cualquier resolución, en vez de % de pantalla.
		local W, PAD, GAP = 340, 12, 8
		local H_INFO, H_BTN, H_OPT, H_VOL = 80, 42, 34, 40
		local N_OPT = 3                      -- opciones de Grab visibles sin scroll
		local H_GRAB = N_OPT * H_OPT + (N_OPT - 1) * 4 + 8
		local H = PAD * 2 + H_INFO + H_BTN * 2 + H_GRAB + H_VOL + GAP * 4

		-- Panel contenedor: mismo lenguaje que la ventana del Analyzer.
		setp(st, list, "AnchorPoint", Vector2.new(0.5, 0.5))
		setp(st, list, "Position", UDim2.new(0.5, 0, 0.5, 0))
		setp(st, list, "Size", UDim2.fromOffset(W, H))
		setp(st, list, "BackgroundColor3", C.bg)
		setp(st, list, "BackgroundTransparency", glow and 0.12 or 0.02)
		setp(st, list, "BorderSizePixel", 0)
		setp(st, list, "ScrollBarThickness", 0)
		-- Alto exacto al contenido: el panel no debe desplazarse (fix_scroll del juego
		-- podría agrandar el canvas y dejar "aire" o mover el contenido).
		setp(st, list, "ScrollingEnabled", false)
		setp(st, list, "CanvasPosition", Vector2.zero)
		setp(st, list, "AutomaticCanvasSize", Enum.AutomaticSize.Y)
		setp(st, list, "CanvasSize", UDim2.new())
		addOnce(list, "UICorner", { CornerRadius = DSx.corner.lg })
		-- Vidrio: luz desde arriba en el fondo y en el borde, y sombra suave detrás.
		addOnce(list, "UIGradient", { Rotation = 90,
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 205, 212)) })
		local filo = addOnce(list, "UIStroke", { Color = C.text, Transparency = 0.6, Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
		addOnce(filo, "UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0.1, 0.85) })
		save(st, profile)
		addNamed(profile, "sombra", "ImageLabel", { Active = false, BackgroundTransparency = 1,
			Image = "rbxassetid://6014261993", ImageColor3 = Color3.new(), ImageTransparency = 0.5,
			ScaleType = Enum.ScaleType.Slice, SliceCenter = Rect.new(49, 49, 450, 450),
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, 4),
			Size = UDim2.fromOffset(W + 44, H + 44), ZIndex = list.ZIndex - 1 })
		addOnce(list, "UIPadding", { PaddingTop = UDim.new(0, PAD), PaddingBottom = UDim.new(0, PAD),
			PaddingLeft = UDim.new(0, PAD), PaddingRight = UDim.new(0, PAD) })
		local lay = list:FindFirstChildOfClass("UIListLayout")
		if lay then
			st.layPad = st.layPad or lay.Padding
			lay.Padding = UDim.new(0, GAP)
		end

		local function box(f, h, role, alpha)
			if not f then return end
			setp(st, f, "Size", UDim2.new(1, 0, 0, h))
			setp(st, f, "BackgroundColor3", C[role or "surface"])
			setp(st, f, "BackgroundTransparency", alpha or 0)
			setp(st, f, "BorderSizePixel", 0)
			addOnce(f, "UICorner", { CornerRadius = UDim.new(0, 10) })
		end
		local function txt(t, font, size, color, xAlign)
			if not t then return end
			setp(st, t, "BackgroundTransparency", 1)
			setp(st, t, "Font", font)
			setp(st, t, "TextScaled", false)
			setp(st, t, "TextSize", size)
			setp(st, t, "TextColor3", color or C.text)
			setp(st, t, "TextWrapped", false)
			setp(st, t, "TextTruncate", Enum.TextTruncate.AtEnd)
			if xAlign then setp(st, t, "TextXAlignment", xAlign) end
		end

		local info = list:FindFirstChild("info")
		local clone = list:FindFirstChild("clone_avatar")
		local grab = list:FindFirstChild("grab")
		local vol = list:FindFirstChild("volume")

		-- Cabecera: avatar en su marco, nombre y @usuario.
		if info then
			box(info, H_INFO, "surface", glow and 0.35 or 0)
			local av, nm = info:FindFirstChild("avatar"), info:FindFirstChild("name")
			if av then
				setp(st, av, "AnchorPoint", Vector2.new(0, 0.5))
				setp(st, av, "Position", UDim2.new(0, 10, 0.5, 0))
				setp(st, av, "Size", UDim2.fromOffset(60, 60))
				setp(st, av, "BackgroundColor3", C.bg)
				setp(st, av, "BackgroundTransparency", 0.25)
				addOnce(av, "UICorner", { CornerRadius = UDim.new(0, 12) })
				addOnce(av, "UIStroke", { Color = C.accent, Transparency = 0.35, Thickness = 1.5 })
			end
			if nm then
				local id = targetId(display)
				local plr = id and Players:GetPlayerByUserId(id)
				setp(st, nm, "AnchorPoint", Vector2.new(0, 0))
				setp(st, nm, "Position", UDim2.new(0, 84, 0, plr and 18 or 0))
				setp(st, nm, "Size", UDim2.new(1, -96, plr and 0 or 1, plr and 24 or 0))
				txt(nm, Enum.Font.GothamBold, 19, C.text, Enum.TextXAlignment.Left)
				addNamed(info, "usuario", "TextLabel", { Visible = plr ~= nil, Text = plr and ("@" .. plr.Name) or "",
					BackgroundTransparency = 1, Position = UDim2.fromOffset(84, 43), Size = UDim2.new(1, -96, 0, 18),
					Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = C.subtext, ZIndex = nm.ZIndex,
					TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
			end
			-- Si el juego escribe tarde el nombre o la foto, se vuelve a cuadrar.
			if not st.cuadra then
				st.cuadra = true
				local function cuadrar() task.defer(function() pcall(Q.sincronizar, display, st) end) end
				if nm then qc(nm:GetPropertyChangedSignal("Text"):Connect(cuadrar)) end
				if av then qc(av:GetPropertyChangedSignal("Image"):Connect(cuadrar)) end
			end
			pcall(Q.sincronizar, display, st)
			-- Otro jugador sin cerrar el menú: se actualiza la cabecera.
			local pi = display:FindFirstChild("player_info")
			if pi and pi:IsA("ValueBase") and st.pi ~= pi then
				st.pi = pi
				qc(pi.Changed:Connect(function() task.defer(function() pcall(Q.skin, display, st) end) end))
			end
		end

		-- Botones de acción.
		local function accion(f, role, alpha, font, color)
			if not f then return end
			box(f, H_BTN, role, alpha)
			addOnce(f, "UIGradient", { Rotation = 90,
				Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(218, 218, 224)) })
			local borde = addOnce(f, "UIStroke", { Color = C.text, Transparency = 0.75, Thickness = 1,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
			addOnce(borde, "UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0, 0.9) })
			local a = f:FindFirstChild("activate")
			if not a then return end
			setp(st, a, "Size", UDim2.new(1, 0, 1, 0)); setp(st, a, "Position", UDim2.new())
			txt(a, font, 15, color)
			hover(st, a, f, function() return { BackgroundColor3 = DSx.lighten(C[role], 0.08) } end,
				function() return { BackgroundColor3 = C[role] } end)
		end
		accion(clone, "surface", glow and 0.35 or 0, Enum.Font.GothamMedium, C.text)
		accion(st.btnFrame, "accent", glow and 0.1 or 0, Enum.Font.GothamBold, C.onAccent)

		-- Grab: lista compacta de opciones (3 visibles, el resto con scroll).
		if grab then
			box(grab, H_GRAB, "surface", glow and 0.35 or 0)
			local gbg = grab:FindFirstChild("bg")
			if gbg then
				setp(st, gbg, "BackgroundTransparency", 1)
				local gl = gbg:FindFirstChild("list")
				if gl then
					setp(st, gl, "Position", UDim2.new(0, 4, 0, 4))
					setp(st, gl, "Size", UDim2.new(1, -8, 1, -8))
					setp(st, gl, "BackgroundTransparency", 1)
					setp(st, gl, "ScrollBarThickness", 2)
					setp(st, gl, "ScrollBarImageColor3", C.accent)
					setp(st, gl, "AutomaticCanvasSize", Enum.AutomaticSize.Y)
					setp(st, gl, "CanvasSize", UDim2.new())
					local grid = gl:FindFirstChildOfClass("UIGridLayout")
					if grid then
						st.gridCell = st.gridCell or grid.CellSize
						st.gridPad = st.gridPad or grid.CellPadding
						grid.CellSize = UDim2.new(1, -4, 0, H_OPT)
						grid.CellPadding = UDim2.fromOffset(0, 4)
					end
					for _, b in ipairs(gl:GetChildren()) do
						if b:IsA("TextButton") then
							setp(st, b, "BackgroundColor3", C.card or C.bg)
							setp(st, b, "BackgroundTransparency", 0.45)
							addOnce(b, "UICorner", { CornerRadius = UDim.new(0, 8) })
							txt(b, Enum.Font.GothamMedium, 14, C.text)
							hover(st, b, b, function() return { BackgroundColor3 = C.accent, BackgroundTransparency = 0.55 } end,
								function() return { BackgroundColor3 = C.card or C.bg, BackgroundTransparency = 0.45 } end)
						end
					end
				end
			end
		end

		-- Volumen: pista + tirador con icono de altavoz en lugar del texto.
		if vol then
			box(vol, H_VOL, "surface", glow and 0.35 or 0)
			local knob = vol:FindFirstChild("drag")
			if knob then
				local riel = addNamed(vol, "riel", "Frame", { AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -24, 0, 4), BorderSizePixel = 0,
					BackgroundColor3 = C.text, BackgroundTransparency = 0.82, Active = false, ZIndex = knob.ZIndex - 1 })
				addOnce(riel, "UICorner", { CornerRadius = UDim.new(1, 0) })
				-- Ancho original: el script del juego calcula el volumen con él.
				setp(st, knob, "Size", UDim2.new(knob.Size.X.Scale, knob.Size.X.Offset, 1, -8))
				setp(st, knob, "Position", UDim2.new(knob.Position.X.Scale, knob.Position.X.Offset, 0, 4))
				setp(st, knob, "BackgroundColor3", C.accent)
				setp(st, knob, "BackgroundTransparency", 0)
				setp(st, knob, "Font", Enum.Font.GothamMedium)
				-- El texto del juego ("Volumen (Voz y herramientas)") no cabe a tamaño fijo
				-- en el tirador (~64 px): se escala dentro de su caja, máx. 11 px.
				setp(st, knob, "TextScaled", true)
				addOnce(knob, "UITextSizeConstraint", { MaxTextSize = 11, MinTextSize = 6 })
				setp(st, knob, "TextWrapped", true)
				setp(st, knob, "TextColor3", C.onAccent)
				addOnce(knob, "UICorner", { CornerRadius = UDim.new(0, 8) })
				-- Icono incluido en el propio cliente de Roblox (blanco: se tiñe con el tema).
				addOnce(knob, "ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(22, 22),
					BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Fit, Active = false,
					ImageColor3 = C.onAccent, ZIndex = knob.ZIndex + 1,
					Image = "rbxasset://textures/ui/VoiceChat/Misc/MuteAllSpeaker.png" })
				Q.sinTexto(st, knob)
				for _, d in ipairs(knob:GetDescendants()) do
					if d:IsA("TextLabel") or d:IsA("TextButton") then Q.sinTexto(st, d) end
				end
				Q.soloHorizontal(st, knob)
			end
		end

		-- "<" pegado a la esquina superior izquierda del panel.
		local exit = profile:FindFirstChild("exit")
		if exit then
			setp(st, exit, "AnchorPoint", Vector2.new(1, 0))
			setp(st, exit, "Position", UDim2.new(0.5, -(W / 2) - 6, 0.5, -(H / 2)))
			setp(st, exit, "Size", UDim2.fromOffset(40, 40))
			setp(st, exit, "BackgroundColor3", C.bg)
			setp(st, exit, "BackgroundTransparency", glow and 0.12 or 0.02)
			addOnce(exit, "UICorner", { CornerRadius = DSx.corner.sm })
			txt(exit, Enum.Font.GothamBold, 18, C.subtext)
		end
	end

	-- Re-pintar al cambiar de tema (solo si sigue aplicado).
	onRepaint(function()
		for display, st in pairs(Q.applied) do
			if display.Parent then pcall(Q.skin, display, st) end
		end
	end)

	local function restore()
		for display, st in pairs(Q.applied) do
			pcall(function()
				st.turno = (st.turno or 0) + 1            -- corta la animación en curso
				Q.quitarCopia(st)
				Q.mostrar(st)
				if st.btnFrame then st.btnFrame:Destroy() end
				if st.soltarEje then pcall(st.soltarEje) end
				if st.fotoT then
					st.fotoId = nil                       -- corta la espera de la foto
					pcall(function() display.bg.profile.list.info.avatar.ImageTransparency = st.fotoT end)
				end
				for inst, o in pairs(st.orig or {}) do
					if inst.Parent then
						for k, v in pairs(o) do pcall(function() inst[k] = v end) end
						for _, ch in ipairs(inst:GetChildren()) do
							if ch.Name:sub(1, 5) == "nx_q_" then ch:Destroy() end
						end
					end
				end
				local lay = display:FindFirstChild("bg") and display.bg.profile.list:FindFirstChildOfClass("UIListLayout")
				if lay and st.layPad then lay.Padding = st.layPad end
				local gl = display.bg.profile.list:FindFirstChild("grab")
				local grid = gl and gl:FindFirstChild("bg") and gl.bg:FindFirstChild("list")
					and gl.bg.list:FindFirstChildOfClass("UIGridLayout")
				if grid and st.gridCell then grid.CellSize = st.gridCell; grid.CellPadding = st.gridPad end
				if st.title then st.title.Visible = st.titleVis end
				if st.glist then st.glist.Size = st.gSize; st.glist.Position = st.gPos end
				for f, lo in pairs(st.lo) do if f.Parent then f.LayoutOrder = lo end end
			end)
		end
		Q.applied = {}
	end

	-- Suelta el menú anterior: conexiones, copias y referencias.
	local function soltarMenu()
		for _, c in ipairs(Q.conns) do pcall(function() c:Disconnect() end) end
		Q.conns = {}
		restore()
	end

	local function hook(ctp)
		if Q.parado then return end
		soltarMenu()
		local function try()
			local d = ctp:FindFirstChild("display")
			if d then pcall(apply, d) end
		end
		try()
		-- Cada vez que el menú se abre (bg visible) se re-verifica el estado.
		local d0 = ctp:FindFirstChild("display")
		local bg0 = d0 and d0:FindFirstChild("bg")
		if bg0 then
			qc(bg0:GetPropertyChangedSignal("Visible"):Connect(function()
				local abierto = bg0.Visible
				if abierto then Q.openedAt = os.clock() end
				task.defer(function()
					if abierto then try() end
					local st = Q.applied[d0]
					if not st or bg0.Visible ~= abierto then return end
					if not pcall(Q.animar, d0, st, abierto) then Q.mostrar(st); Q.quitarCopia(st) end
				end)
			end))
			-- Quién se ha pulsado en el mundo: al abrirse, el menú espera a tener sus datos.
			local raton = player:GetMouse()
			qc(UserInputService.InputBegan:Connect(function(inp, gp)
				local t = inp.UserInputType
				if gp or t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
				Q.pulsado = nil
				local o = raton.Target
				while o and o ~= workspace do
					local plr = Players:GetPlayerFromCharacter(o)
					if plr then Q.pulsado = { id = plr.UserId, t = os.clock() }; return end
					o = o.Parent
				end
			end))
			-- Clic fuera del panel (en el mundo 3D) → cerrar como lo haría "<".
			qc(UserInputService.InputBegan:Connect(function(inp, gp)
				if gp or not bg0.Visible then return end
				local t = inp.UserInputType
				if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
				if Q.openedAt and os.clock() - Q.openedAt < 0.3 then return end  -- el clic que lo abrió
				local list = bg0:FindFirstChild("profile") and bg0.profile:FindFirstChild("list")
				local exit = bg0:FindFirstChild("profile") and bg0.profile:FindFirstChild("exit")
				if not list then return end
				local p = inp.Position
				local function inside(g)
					if not g then return false end
					local a, z = g.AbsolutePosition, g.AbsoluteSize
					return p.X >= a.X and p.X <= a.X + z.X and p.Y >= a.Y and p.Y <= a.Y + z.Y
				end
				if inside(list) or inside(exit) then return end
				-- Preferir el propio botón del juego (su script hace el cierre completo).
				local fired = false
				if exit and firesignal then
					fired = pcall(firesignal, exit.MouseButton1Click)
						or pcall(firesignal, exit.Activated)
				end
				if not fired then bg0.Visible = false end
			end))
		end
		qc(ctp.DescendantAdded:Connect(function(x)
			if x.Name == "display" or x.Name == "list" or x.Name == "clone_avatar" then
				task.defer(try)
			end
		end))
	end

	local ctp = playerGui:FindFirstChild("click_the_player")
	if ctp then hook(ctp) end
	-- El juego puede recrearlo al reaparecer (ResetOnSpawn).
	Q.vigia = playerGui.ChildAdded:Connect(function(c)
		if c.Name == "click_the_player" then task.defer(hook, c) end
	end)

	function Q.stop()
		Q.parado = true
		Q.vigia:Disconnect()
		soltarMenu()
	end
	_G.NXQuick = Q
end

-- ── NXCore integration: avisos + panel admin ─────────────────
NXCore.onReady(function()
	local uid = player.UserId

	-- 2. Advertencia: mostrar popup si existe una para este usuario.
	local warning = NXCore.getWarning(uid)
	if warning then
		task.delay(1.2, function() showNXWarning(warning) end)
	end

	-- 3. Panel admin: solo si el usuario tiene admin = true.
	if NXCore.isAdmin(uid) then
		buildAdminPanel()
	end
end)

-- ====================== ARRASTRE ======================
do
	local dragInputConn, dragEndedConn
	local follow, tx, ty, cx, cy

	local function stopDrag()
		if dragInputConn then dragInputConn:Disconnect(); dragInputConn = nil end
		if dragEndedConn then dragEndedConn:Disconnect(); dragEndedConn = nil end
	end

	track(header.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
		local startMouse = input.Position
		stopDrag()
		local vp = workspace.CurrentCamera.ViewportSize
		local p = main.Position
		local ox = p.X.Scale * vp.X + p.X.Offset
		local oy = p.Y.Scale * vp.Y + p.Y.Offset
		main.Position = UDim2.fromOffset(ox, oy)
		-- Smooth drag: el panel sigue al cursor con suavizado exponencial (sin overshoot,
		-- sin rebote). Independiente del framerate. Se apaga solo al alcanzar el destino.
		tx, ty, cx, cy = ox, oy, ox, oy
		if follow then follow:Disconnect(); follow = nil end
		follow = track(game:GetService("RunService").RenderStepped:Connect(function(dt)
			local a = ANIM.enabled and (1 - math.exp(-dt * 22)) or 1
			cx = cx + (tx - cx) * a; cy = cy + (ty - cy) * a
			if not dragInputConn and math.abs(tx - cx) < 0.5 and math.abs(ty - cy) < 0.5 then
				cx, cy = tx, ty
				follow:Disconnect(); follow = nil
			end
			main.Position = UDim2.fromOffset(math.round(cx), math.round(cy))
		end))

		dragInputConn = track(UserInputService.InputChanged:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.MouseMovement
				or i.UserInputType == Enum.UserInputType.Touch then
				local d = i.Position - startMouse
				tx, ty = ox + d.X, oy + d.Y
				if not ANIM.enabled then main.Position = UDim2.fromOffset(math.round(tx), math.round(ty)) end
			end
		end))

		dragEndedConn = input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then
				stopDrag()
			end
		end)
	end))
end

-- ====================== REDIMENSIONAR (agarre esquina inferior derecha) ======================
-- Agarre de redimensionar POR FUERA del panel: va parented al ScreenGui (no a
-- `main`, que recorta con ClipsDescendants y lo ocultaría) y se pega a la esquina
-- inferior-derecha, 2px hacia afuera. Una función de sync lo mantiene en la
-- esquina al mover o redimensionar la ventana (incluido el arrastre suave por
-- frame y los tweens de maximizar/colapsar).
local resizeGrip = Instance.new("TextButton", gui)
resizeGrip.Name = "ResizeGrip"
resizeGrip.Size = UDim2.new(0, 22, 0, 22)
resizeGrip.AnchorPoint = Vector2.new(0, 0)
resizeGrip.ClipsDescendants = true
resizeGrip.BackgroundTransparency = 1
resizeGrip.Text = ""
resizeGrip.AutoButtonColor = false
resizeGrip.BorderSizePixel = 0
resizeGrip.ZIndex = 5
do
	local function syncResizeGrip()
		resizeGrip.Position = UDim2.new(
			main.Position.X.Scale, main.Position.X.Offset + main.Size.X.Offset + 2,
			main.Position.Y.Scale, main.Position.Y.Offset + main.Size.Y.Offset + 2
		)
	end
	syncResizeGrip()
	track(main:GetPropertyChangedSignal("Position"):Connect(syncResizeGrip))
	track(main:GetPropertyChangedSignal("Size"):Connect(syncResizeGrip))
end
_G.NXEntrada.esconder(1, 16, windowShadow, main, resizeGrip)
do
	-- Icono curvo: un CÍRCULO (Frame con UICorner completo) solo con borde
	-- (UIStroke, sin relleno), centrado en la esquina del grip. El grip recorta
	-- (ClipsDescendants), así que únicamente asoma el cuarto de arco que abraza la
	-- esquina → una línea curva, más notoria que las rayitas. Un punto de acento
	-- en el vértice remata el agarre.
	local arc = Instance.new("Frame", resizeGrip)
	arc.Name = "Arc"
	arc.AnchorPoint = Vector2.new(0, 0)
	arc.Size = UDim2.fromOffset(34, 34)
	arc.Position = UDim2.fromOffset(-17, -17)   -- centro del círculo = esquina interior (0,0): arco volteado
	arc.BackgroundTransparency = 1
	arc.ZIndex = 6
	Instance.new("UICorner", arc).CornerRadius = UDim.new(0, 17)  -- = círculo
	local arcStroke = Instance.new("UIStroke", arc)
	arcStroke.Color = C.accent
	arcStroke.Thickness = 2.5
	arcStroke.Transparency = 0.1
	themed(arcStroke, "Color", "accent")

	-- Punto en el vértice exterior de la esquina.
	local dot = Instance.new("Frame", resizeGrip)
	dot.Name = "Dot"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Size = UDim2.fromOffset(4, 4)
	dot.Position = UDim2.fromOffset(4, 4)
	dot.BorderSizePixel = 0
	dot.BackgroundColor3 = C.accent
	dot.BackgroundTransparency = 0.1
	dot.ZIndex = 7
	themed(dot, "BackgroundColor3", "accent")
	Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)

	track(resizeGrip.MouseEnter:Connect(function()
		if not ANIM.enabled then return end
		motionTween(arcStroke, TweenInfo.new(0.12), { Transparency = 0, Thickness = 3.2 })
		motionTween(dot, TweenInfo.new(0.12), { BackgroundTransparency = 0 })
	end))
	track(resizeGrip.MouseLeave:Connect(function()
		if not ANIM.enabled then return end
		motionTween(arcStroke, TweenInfo.new(0.18), { Transparency = 0.1, Thickness = 2.5 })
		motionTween(dot, TweenInfo.new(0.18), { BackgroundTransparency = 0.1 })
	end))
end

local resInputConn, resEndedConn
local function stopResize()
	if resInputConn then resInputConn:Disconnect(); resInputConn = nil end
	if resEndedConn then resEndedConn:Disconnect(); resEndedConn = nil end
end

track(resizeGrip.InputBegan:Connect(function(input)
	local t = input.UserInputType
	if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
	local startMouse = input.Position
	local startSize = main.AbsoluteSize
	stopResize()
	resInputConn = track(UserInputService.InputChanged:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.MouseMovement
			or i.UserInputType == Enum.UserInputType.Touch then
			local d = i.Position - startMouse
			local newW = math.max(MIN_W, startSize.X + d.X)
			local newH = math.max(MIN_H, startSize.Y + d.Y)
			main.Size = UDim2.new(0, newW, 0, newH)
		end
	end))
	resEndedConn = input.Changed:Connect(function()
		if input.UserInputState == Enum.UserInputState.End then stopResize() end
	end)
end))

-- ====================== AVISOS ======================
if not httpRequest then
	statusLabel.Text = "Aviso: " .. EXECUTOR_NAME .. " no expone 'request'. " .. (store.opsec ~= false
		and "Con OPSEC activo no se puede consultar Roblox: apágalo en Ajustes."
		or "Se usará game:HttpGet.")
end
if _G._NX_shouldProxy and _G._NX_shouldProxy("https://users.roblox.com") then
	statusLabel.Text = statusLabel.Text .. " · Proxy"
end

-- ====================== NX BROADCAST · AVISOS REMOTOS ======================
-- Sistema para que TÚ (el autor) envíes mensajes/warnings a CUALQUIERA que
-- ejecute el script, EN VIVO. Funciona igual que NX Tags: lees un JSON público
-- en GitHub; cuando lo editas (commit), a los pocos segundos le sale el aviso a
-- todos los que tengan el script abierto. Toast premium (glass/neon) que respeta
-- el tema en vivo y el toggle de animaciones. Las imágenes son OPCIONALES: si el
-- campo "image" trae un rbxassetid válido, se usa; si no, sale un emoji por tipo.
--
--   Cómo ENVIAR un aviso  (editas messages.json en tu repo y haces commit):
--   {
--     "messages": [
--       {
--         "id": "2026-06-21-bienvenida",   -- ÚNICO; sirve para no repetir
--         "type": "info",                   -- info | warn | error | success
--         "title": "Bienvenido a NX",
--         "body":  "Gracias por usar la herramienta.",
--         "image": "",                       -- rbxassetid OPCIONAL (cuando tengas el ID)
--         "duration": 8,                     -- seg en pantalla; 0 = fijo (cierra a mano)
--         "once": true,                      -- true = se muestra UNA vez por persona
--         "enabled": true,                   -- false = borrador (no se muestra)
--         "expires": 0,                      -- os.time() límite; 0 = nunca caduca
--         "targets": []                      -- [] = TODOS; [userId,...] = solo esos
--       }
--     ]
--   }
--
--   Pruebas rápidas SIN tocar GitHub (consola del executor):
--     _G.NXBroadcast.test()         -- muestra un toast de cada tipo
--     _G.NXBroadcast.refresh()      -- re-descarga el JSON ahora mismo
--     _G.NXBroadcast.clearSeen()    -- olvida los "once" (vuelven a salir)
--     _G.NXBroadcast.show({ type="warn", title="Hola", body="Texto", duration=6 })
--     _G.NXBroadcast.modal({ title="Error al unirse", body="...", errorCode=600 })
do
    local CONFIG = {
        --  EDITA esta URL a tu repo de avisos (raw de GitHub).
        URL     = ("https://" .. "raw.githubuser" .. "content.com/" .. "dree" .. "nnx" .. "/nx-messages/" .. "refs/heads/main/messages.json"),
        REFRESH = 120,   -- seg entre re-descargas (avisos nuevos en vivo). 0 = solo al iniciar.
        RETRY   = 20,    -- seg para reintentar si la primera descarga falla.
        WIDTH   = 330,   -- ancho del toast (px).
        DEFAULT_DURATION = 8,
        MAX_VISIBLE = 4, -- máximo de toasts a la vez (los viejos se cierran solos).
        GAP = 0.18,      -- pausa entre toasts encolados (para que entren escalonados).
    }

    -- ---- persistencia "ya visto" (archivo propio; NO toca el store del tema) ----
    local SEEN_FILE = "NX_msgs_seen.json"
    local seen = {}
    if hasFS then
        pcall(function()
            if isfile(SEEN_FILE) then
                local d = HttpService:JSONDecode(readfile(SEEN_FILE))
                if type(d) == "table" then seen = d end
            end
        end)
    end
    local function markSeen(id)
        if not id then return end
        seen[tostring(id)] = true
        if hasFS then
            pcall(function() writefile(SEEN_FILE, HttpService:JSONEncode(seen)) end)
        end
    end

    -- ---- color e icono por tipo (usan los roles del tema => respetan el tema en vivo) ----
    local function typeRole(t)
        t = tostring(t or "info"):lower()
        if t == "warn" or t == "warning" then return "warn" end
        if t == "error" or t == "bad" or t == "danger" then return "bad" end
        if t == "success" or t == "ok" or t == "good" then return "good" end
        return "accent"
    end
    local function typeColor(t) return C[typeRole(t)] or C.accent end
    local function typeEmoji(t)
        t = tostring(t or "info"):lower()
        if t == "warn" or t == "warning" then return "!" end
        if t == "error" or t == "bad" or t == "danger" then return "X" end
        if t == "success" or t == "ok" or t == "good" then return "+" end
        return "i"
    end

    -- ---- normaliza la imagen opcional (acepta número, "123" o "rbxassetid://123") ----
    local CP = game:GetService("ContentProvider")
    local function normImg(v)
        if v == nil then return nil end
        if type(v) == "number" then v = "rbxassetid://" .. v end
        v = tostring(v)
        if v == "" or v == "rbxassetid://0" then return nil end
        local d = v:match("^(%d+)$"); if d then v = "rbxassetid://" .. d end
        return (v:match("^rbxassetid://%d+$") or v:match("^rbxthumb") or v:match("^http")) and v or nil
    end

    -- ---- contenedor (esquina superior derecha del ScreenGui) ----
    local holder = Instance.new("Frame")
    holder.Name = "NXBroadcast"
    holder.AnchorPoint = Vector2.new(1, 0)
    holder.Position = UDim2.new(1, -16, 0, 16)
    holder.Size = UDim2.new(0, CONFIG.WIDTH, 1, -32)
    holder.BackgroundTransparency = 1
    holder.ClipsDescendants = false
    holder.ZIndex = 300
    holder.Parent = gui
    local hlist = Instance.new("UIListLayout", holder)
    hlist.FillDirection = Enum.FillDirection.Vertical
    hlist.HorizontalAlignment = Enum.HorizontalAlignment.Right
    hlist.VerticalAlignment = Enum.VerticalAlignment.Top
    hlist.SortOrder = Enum.SortOrder.LayoutOrder
    hlist.Padding = UDim.new(0, 10)

    local live = {}        -- toasts vivos: { slot, card, type, hovered, accentEls, dismiss }
    local order = 0

    -- Al cambiar de tema, re-aplica el color de tipo (acento/warn/bad/good) a cada toast vivo.
    onRepaint(function()
        for _, ti in ipairs(live) do
            local col = typeColor(ti.type)
            for _, el in ipairs(ti.accentEls) do
                pcall(function() el.inst[el.prop] = col end)
            end
        end
    end)

    -- Cierra los toasts más viejos si pasamos del máximo visible.
    local function reflowLimit()
        while #live > CONFIG.MAX_VISIBLE do
            local oldest = live[1]
            if oldest and oldest.dismiss then oldest.dismiss() else table.remove(live, 1) end
        end
    end

    -- ---- crea y muestra un toast ----
    local function showToast(opts)
        opts = opts or {}
        local mtype = opts.type or "info"
        local col   = typeColor(mtype)
        order = order + 1

        local slot = Instance.new("Frame")
        slot.Name = "Slot"
        slot.BackgroundTransparency = 1
        slot.Size = UDim2.new(0, CONFIG.WIDTH, 0, 0)
        slot.AutomaticSize = Enum.AutomaticSize.Y
        slot.ClipsDescendants = false
        slot.LayoutOrder = -order          -- los nuevos salen ARRIBA
        slot.ZIndex = 301
        slot.Parent = holder

        -- CanvasGroup: nos deja desvanecer TODO el toast con una sola propiedad.
        local card = Instance.new("CanvasGroup")
        card.Name = "Card"
        card.Size = UDim2.new(1, 0, 0, 0)
        card.AutomaticSize = Enum.AutomaticSize.Y
        card.GroupTransparency = ANIM.enabled and 1 or 0
        card.Position = ANIM.enabled and UDim2.new(0, CONFIG.WIDTH, 0, 0) or UDim2.new(0, 0, 0, 0)
        card.ZIndex = 301
        card.Parent = slot
        _G.NXDS.fondoAviso(card)

        -- botón cerrar
        local close = Instance.new("TextButton", card)
        close.AnchorPoint = Vector2.new(1, 0)
        close.Position = UDim2.new(1, -8, 0, 8)
        close.Size = UDim2.new(0, 20, 0, 20)
        close.BackgroundTransparency = 1
        close.Text = "✕"
        close.Font = Enum.Font.GothamBold
        close.TextSize = 14
        close.TextColor3 = C.subtext
        close.AutoButtonColor = false
        close.ZIndex = 305
        themed(close, "TextColor3", "subtext")

        -- contenido (con padding; el list-layout apila cabecera + cuerpo + progreso)
        local content = Instance.new("Frame", card)
        content.BackgroundTransparency = 1
        content.Size = UDim2.new(1, 0, 0, 0)
        content.AutomaticSize = Enum.AutomaticSize.Y
        content.ZIndex = 302
        local cpad = Instance.new("UIPadding", content)
        cpad.PaddingLeft = UDim.new(0, 16)
        cpad.PaddingRight = UDim.new(0, 30)
        cpad.PaddingTop = UDim.new(0, 12)
        cpad.PaddingBottom = UDim.new(0, 12)
        local clist = Instance.new("UIListLayout", content)
        clist.FillDirection = Enum.FillDirection.Vertical
        clist.SortOrder = Enum.SortOrder.LayoutOrder
        clist.Padding = UDim.new(0, 6)

        -- cabecera: icono + título
        local head = Instance.new("Frame", content)
        head.BackgroundTransparency = 1
        head.Size = UDim2.new(1, 0, 0, 24)
        head.LayoutOrder = 1
        head.ZIndex = 302

        local iconBg = Instance.new("Frame", head)
        iconBg.Size = UDim2.new(0, 24, 0, 24)
        iconBg.BackgroundColor3 = col
        iconBg.BackgroundTransparency = 0.82
        iconBg.BorderSizePixel = 0
        iconBg.ZIndex = 302
        Instance.new("UICorner", iconBg).CornerRadius = UDim.new(0, 7)

        local emoji = Instance.new("TextLabel", iconBg)
        emoji.BackgroundTransparency = 1
        emoji.Size = UDim2.new(1, 0, 1, 0)
        emoji.Text = typeEmoji(mtype)
        emoji.Font = Enum.Font.GothamBold
        emoji.TextSize = 14
        emoji.ZIndex = 303

        local img = Instance.new("ImageLabel", iconBg)
        img.BackgroundTransparency = 1
        img.Size = UDim2.new(1, 0, 1, 0)
        img.Visible = false
        img.ScaleType = Enum.ScaleType.Fit
        img.ZIndex = 303
        Instance.new("UICorner", img).CornerRadius = UDim.new(0, 7)

        local title = Instance.new("TextLabel", head)
        title.BackgroundTransparency = 1
        title.Position = UDim2.new(0, 32, 0, 0)
        title.Size = UDim2.new(1, -32, 1, 0)
        title.Text = tostring(opts.title or "Aviso")
        title.Font = Enum.Font.GothamBold
        title.TextSize = 15
        title.TextColor3 = C.text
        title.TextXAlignment = Enum.TextXAlignment.Left
        title.TextYAlignment = Enum.TextYAlignment.Center
        title.TextTruncate = Enum.TextTruncate.AtEnd
        title.ZIndex = 302
        themed(title, "TextColor3", "text")

        -- cuerpo (se ajusta solo en altura)
        local body = Instance.new("TextLabel", content)
        body.BackgroundTransparency = 1
        body.Size = UDim2.new(1, 0, 0, 0)
        body.AutomaticSize = Enum.AutomaticSize.Y
        body.Text = tostring(opts.body or "")
        body.Font = Enum.Font.Gotham
        body.TextSize = 13
        body.TextColor3 = C.subtext
        body.TextWrapped = true
        body.TextXAlignment = Enum.TextXAlignment.Left
        body.TextYAlignment = Enum.TextYAlignment.Top
        body.LayoutOrder = 2
        body.ZIndex = 302
        themed(body, "TextColor3", "subtext")
        if body.Text == "" then body.Visible = false end

        -- imagen opcional: si el id carga bien, sustituye el emoji por la imagen
        local idImg = normImg(opts.image)
        if idImg then
            task.spawn(function()
                local probe = Instance.new("ImageLabel"); probe.Image = idImg
                local ok = pcall(function() CP:PreloadAsync({ probe }) end)
                probe:Destroy()
                if ok and img.Parent then
                    img.Image = idImg; img.Visible = true; emoji.Visible = false
                end
            end)
        end

        -- barra de progreso (cuenta atrás) si hay duración
        local duration = tonumber(opts.duration) or CONFIG.DEFAULT_DURATION
        local progFill
        if duration and duration > 0 then
            local ptrack = Instance.new("Frame", content)
            ptrack.Size = UDim2.new(1, 0, 0, 3)
            ptrack.BackgroundColor3 = C.neutral
            ptrack.BackgroundTransparency = 0.3
            ptrack.BorderSizePixel = 0
            ptrack.LayoutOrder = 3
            ptrack.ZIndex = 302
            themed(ptrack, "BackgroundColor3", "neutral")
            Instance.new("UICorner", ptrack).CornerRadius = UDim.new(1, 0)
            progFill = Instance.new("Frame", ptrack)
            progFill.Size = UDim2.new(1, 0, 1, 0)
            progFill.BackgroundColor3 = col
            progFill.BorderSizePixel = 0
            progFill.ZIndex = 303
            Instance.new("UICorner", progFill).CornerRadius = UDim.new(1, 0)
        end

        -- registro del toast (para repaint de color y para el límite de visibles)
        local entry = {
            slot = slot, card = card, type = mtype, hovered = false, _dead = false,
            accentEls = {
                { inst = iconBg, prop = "BackgroundColor3" },
            },
        }
        if progFill then table.insert(entry.accentEls, { inst = progFill, prop = "BackgroundColor3" }) end

        local function dismiss()
            if entry._dead then return end
            entry._dead = true
            for i, v in ipairs(live) do if v == entry then table.remove(live, i) break end end
            motionTween(card, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                { GroupTransparency = 1, Position = UDim2.new(0, CONFIG.WIDTH, 0, 0) }, function()
                    if slot and slot.Parent then slot:Destroy() end
                end)
        end
        entry.dismiss = dismiss

        close.MouseButton1Click:Connect(dismiss)
        card.MouseEnter:Connect(function() entry.hovered = true end)
        card.MouseLeave:Connect(function() entry.hovered = false end)

        table.insert(live, entry)
        reflowLimit()

        -- animación de entrada (slide desde la derecha + fade)
        motionTween(card, TweenInfo.new(0.34, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
            { GroupTransparency = 0, Position = UDim2.new(0, 0, 0, 0) })

        -- cuenta atrás (se pausa mientras el cursor está encima)
        if duration and duration > 0 then
            task.spawn(function()
                local elapsed = 0
                while elapsed < duration and not entry._dead and slot.Parent do
                    task.wait(0.05)
                    if not entry.hovered then
                        elapsed = elapsed + 0.05
                        if progFill then
                            local frac = math.clamp(1 - (elapsed / duration), 0, 1)
                            progFill.Size = UDim2.new(frac, 0, 1, 0)
                        end
                    end
                end
                if not entry._dead then dismiss() end
            end)
        end

        return entry
    end

    -- [ELIMINADO] Bloqueo remoto por tiempo. Limpia bloqueos viejos que quedaran en disco.
    _G.NX_LOCK = nil
    if hasFS then pcall(function() if isfile("NX_lock.json") then delfile("NX_lock.json") end end) end

    -- ---- decidir si un mensaje se muestra a ESTE usuario ----
    local shownSession = {}    -- ids ya mostrados en esta sesión (evita repetir al refrescar)
    -- Sin "id" (o vacío) se identifica por su contenido: si no, el aviso salía de
    -- nuevo en cada refresco e ignoraba "once". Editar el texto lo vuelve a mostrar.
    local function idDe(m)
        if m.id ~= nil and tostring(m.id) ~= "" then return tostring(m.id) end
        return "auto:" .. table.concat({ tostring(m.type), tostring(m.title), tostring(m.body), tostring(m.image) }, "|")
    end
    local function eligible(m)
        if type(m) ~= "table" then return false end
        if m.enabled == false then return false end
        -- [SIN BANEOS] Restos del sistema de bloqueo/expulsión falsa: nunca se muestran.
        if m.unlock or m.lock or m.lockSeconds or m.lockMinutes or m.style == "roblox" then return false end
        local exp = tonumber(m.expires)
        if exp and exp > 0 and os.time() > exp then return false end
        local tg = m.targets
        if type(tg) == "table" and #tg > 0 then
            local me, ok = player.UserId, false
            for _, u in ipairs(tg) do if tonumber(u) == me then ok = true; break end end
            if not ok then return false end
        end
        local id = idDe(m)
        if shownSession[id] then return false end
        if m.once and seen[id] then return false end
        return true
    end

    -- ---- procesa el JSON descargado y encola los avisos elegibles ----
    local function consume(decoded)
        local list = decoded
        if type(decoded) == "table" and decoded.messages then list = decoded.messages end
        if type(list) ~= "table" then return end
        -- acepta array [..] o diccionario { id = {..} }
        local arr = {}
        if #list > 0 then
            arr = list
        else
            for k, v in pairs(list) do
                if type(v) == "table" then v.id = v.id or k; table.insert(arr, v) end
            end
        end
        task.spawn(function()
            for _, m in ipairs(arr) do
                if eligible(m) then
                    local id = idDe(m)
                    shownSession[id] = true
                    if m.once then markSeen(id) end
                    do
                        while _G.NXEntrada.activa and gui.Parent do task.wait(0.2) end   -- tras la entrada
                        pcall(showToast, {
                            type = m.type, title = m.title, body = m.body, image = m.image,
                            duration = tonumber(m.duration) or CONFIG.DEFAULT_DURATION,
                        })
                    end
                    task.wait(CONFIG.GAP)
                end
            end
        end)
    end

    local function fetchNow()
        task.spawn(function()
            local body = rawGet(CONFIG.URL)
            if not body then return end
            local ok, decoded = pcall(function() return HttpService:JSONDecode(body) end)
            if ok and type(decoded) == "table" then consume(decoded) end
        end)
    end

    -- ---- arranque: primer intento con reintentos + refresco periódico ----
    task.spawn(function()
        local got = false
        while not got and gui.Parent do
            local body = rawGet(CONFIG.URL)
            if body then
                local ok, decoded = pcall(function() return HttpService:JSONDecode(body) end)
                if ok and type(decoded) == "table" then got = true; consume(decoded) end
            end
            if not got then task.wait(CONFIG.RETRY) end
        end
        if CONFIG.REFRESH and CONFIG.REFRESH > 0 then
            while gui.Parent do
                task.wait(CONFIG.REFRESH)
                if gui.Parent then fetchNow() end
            end
        end
    end)

    -- ---- API pública para pruebas / uso manual ----
    _G.NXBroadcast = {
        show    = function(o) pcall(showToast, o or {}) end,
        refresh = function() fetchNow() end,
        clearSeen = function()
            seen = {}
            if hasFS then pcall(function() writefile(SEEN_FILE, HttpService:JSONEncode(seen)) end) end
        end,
        test = function()
            pcall(showToast, { type = "info",    title = "Aviso de prueba", body = "Esto es un mensaje informativo de NX.", duration = 6 })
            task.delay(0.2, function() pcall(showToast, { type = "success", title = "¡Listo!",  body = "Operación completada con éxito.",      duration = 6 }) end)
            task.delay(0.4, function() pcall(showToast, { type = "warn",    title = "Cuidado",  body = "Esto es una advertencia importante.",   duration = 6 }) end)
            task.delay(0.6, function() pcall(showToast, { type = "error",   title = "Error",    body = "Algo salió mal. Revisa la consola.",    duration = 0 }) end)
        end,
    }
end


-- ====================== NOVEDADES (pestaña exterior) ======================
-- Lengüeta que sobresale del borde superior derecho de la ventana y forma una sola
-- pieza con ella: mismo fondo, mismo borde y ninguna línea entre las dos. Sale UNA vez
-- cuando cambia la lista CAMBIOS: al publicar una versión basta con editar la lista.
-- Un clic abre la sección Novedades dentro de la ventana; "Volver al inicio" la
-- cierra y con ella se va la pestaña.
do
	-- Marcadores del módulo (verificador de origen interno).
	local _rp_mk = { 0x72, 0x70, 0x61, 0x2D, 0x64, 0x37, 0x65, 0x33, 0x61 }
	local CAMBIOS = {
		{ "Añadido", {
			"Pestaña Novedades, unida a la ventana, en cada actualización.",
			"Actividad del jugador si está en tu servidor o es tu amigo.",
			"Interruptor para apagar el análisis rápido, en Ajustes.",
			"Registro local de fallos (NX_registro.txt) para revisar sesiones largas.",
		} },
		{ "Modificado", {
			"Aspecto de cristal con relieve en las ventanas y la barra superior.",
			"Ayu es la paleta por defecto; si ya tenías una guardada, se conserva.",
			"Títulos de categoría con un solo color, según la paleta.",
			"Las tags usan los mismos nombres que los roles de Discord.",
			"Nuevo diseño de las tags sobre la cabeza, con una máscara y corona para el owner.",
			"Todas las tags van más abajo, debajo del icono de voz, para que no las tape.",
			"Cambio más suave de la tag entre tarjeta y círculo; al volver a tarjeta, los textos se descifran.",
			"Nuevo icono de Wi-Fi en la barra superior.",
			"Nueva animación de carga: flechas de datos mientras se consultan las APIs.",
			"Quien lleva tag ya no enseña además su nombre de Roblox sobre la cabeza.",
			"Corregido el TP al pulsar la tag de otro jugador.",
			"Ajustes agrupados por secciones, con los interruptores a la derecha.",
			"Estadísticas con las cifras principales arriba y filas con iconos.",
			"Perfil: etiqueta junto al nombre, anillo de estado y tiempo en el servidor.",
			"Cada dato sale una sola vez: sin repetidos entre secciones.",
			"El historial de nombres está solo en Análisis.",
			"Análisis muestra primero las puntuaciones.",
			"Lista de jugadores en orden alfabético.",
			"Notificaciones con el mismo fondo que los menús.",
			"Roblox ya no traduce por su cuenta los textos del Analyzer.",
			"Fotos de perfil más fiables: si una falla, se vuelve a pedir.",
			"\"Probar\" respeta el interruptor de la bienvenida.",
			"Los datos que Roblox no da se ocultan, sin avisos.",
			"Consultas más estables si Roblox o el worker fallan.",
			"Sesiones largas más estables: menos memoria y sin análisis bloqueados.",
		} },
		{ "Eliminado", {
			"Reparar RPA, en Ajustes.",
		} },
	}
	local huella = 7
	for _, grupo in ipairs(CAMBIOS) do
		local txt = grupo[1] .. "|" .. table.concat(grupo[2], "|")
		for i = 1, #txt do huella = (huella * 31 + txt:byte(i)) % 2147483647 end
	end

	local DS, E = _G.NXDS, _G.NXEntrada
	local ANCHO, ALTO, FILO = 108, 28, 2                -- FILO: hueco para dibujar el borde

	-- ── Sección dentro de la ventana ──────────────────────────────────────
	-- Ocupa el sitio del buscador, las pestañas y el contenido mientras está abierta.
	local vista, retirar
	local function mostrarNormal(si)
		searchFrame.Visible, tabBar.Visible, content.Visible = si, si, si
		NXWin.enNovedades = not si
		syncTabIndicator(false)
	end

	-- yaMismo: sin animación, porque otra cosa necesita la ventana (un análisis).
	function NXWin.cerrarNovedades(yaMismo)
		local v = vista
		if not v then return end
		vista = nil
		if retirar then retirar() end
		local function fin()
			E.cancelar(v)
			v:Destroy()
			mostrarNormal(true)
			if not yaMismo and not NXWin.analyzing then showPage(profilePage) end
		end
		if yaMismo then fin() else E.salir(main, 10, { v }, fin) end
	end

	local function abrirSeccion()
		if main.Size.Y.Offset <= 40 then NXWin.toggleCollapse() end   -- estaba minimizada
		local v = Instance.new("Frame")
		v.Name = "Novedades"
		v.Position = UDim2.fromOffset(12, 48)
		v.Size = UDim2.new(1, -24, 1, -60)
		v.BackgroundTransparency = 1
		v.ZIndex = 3

		local marco = Instance.new("Frame", v)
		marco.Size = UDim2.new(1, 0, 1, -(DS.h.button + 10))
		marco.BackgroundTransparency = 1
		local scroll = makeScroll(marco)
		DS.makeCard(scroll, { order = 1, title = "Novedades", subtitle = "Lo que cambia en esta actualización del Analyzer." })
		for n, grupo in ipairs(CAMBIOS) do
			local card = DS.makeCard(scroll, { order = n + 1, title = grupo[1] })
			for k, texto in ipairs(grupo[2]) do
				local l = Instance.new("TextLabel", card)
				l.LayoutOrder = k
				l.Size = UDim2.new(1, 0, 0, 0)
				l.AutomaticSize = Enum.AutomaticSize.Y
				l.BackgroundTransparency = 1
				l.Font = Enum.Font.Gotham
				l.TextSize = DS.text.md
				l.TextWrapped = true
				l.TextXAlignment = Enum.TextXAlignment.Left
				l.Text = texto
				themed(l, "TextColor3", "subtext")
			end
		end

		local volver = DS.makeButton(v, "Volver al inicio", "secondary", { size = UDim2.new(1, -16, 0, DS.h.button) })
		volver.AnchorPoint = Vector2.new(0.5, 1)
		volver.Position = UDim2.fromScale(0.5, 1)
		volver.TextTruncate = Enum.TextTruncate.AtEnd
		volver.MouseButton1Click:Connect(function() NXWin.cerrarNovedades() end)

		v.Parent = main
		vista = v
		mostrarNormal(false)
		E.entrar(main, 10, 0.28, { v })
	end

	-- ── Pestaña unida a la ventana ────────────────────────────────────────
	local function crear()
		local conns = {}
		local fondoMain = main:FindFirstChild("ArcticBg")
		local filoMain = main:FindFirstChildOfClass("UIStroke")
		local neonMain = filoMain:FindFirstChildOfClass("UIGradient")

		-- Recorte: crece desde el borde de la ventana. Las piezas de dentro son más altas
		-- que él, así que abajo no se ven ni sus esquinas ni su borde.
		local tab = Instance.new("Frame")
		tab.Name = "NXNovedades"
		tab.AnchorPoint = Vector2.new(1, 1)
		tab.Size = UDim2.fromOffset(ANCHO + FILO * 2, 0)
		tab.BackgroundTransparency = 1
		tab.ClipsDescendants = true
		tab.ZIndex = 4
		tab.Visible = false

		local function pieza(clase, nombre, z)
			local o = Instance.new(clase, tab)
			o.Name = nombre
			o.Position = UDim2.fromOffset(FILO, FILO)
			o.Size = UDim2.fromOffset(ANCHO, ALTO + 16)
			o.BorderSizePixel = 0
			o.ZIndex = z
			Instance.new("UICorner", o).CornerRadius = DS.corner.md
			return o
		end
		-- Fondo de la ventana: su color y, en los temas con imagen, el mismo trozo de
		-- imagen que queda justo debajo.
		local fondo = pieza("CanvasGroup", "Fondo", 1)
		fondo.BackgroundColor3 = Color3.new()             -- la sombra que la ventana tiene detrás
		fondo.BackgroundTransparency = 0.6
		local tinte = Instance.new("Frame", fondo)
		tinte.Size = UDim2.fromScale(1, 1)
		tinte.BorderSizePixel = 0
		themed(tinte, "BackgroundColor3", "bg")
		local imagen = Instance.new("ImageLabel", fondo)
		imagen.BackgroundTransparency = 1
		imagen.ScaleType = Enum.ScaleType.Crop
		local contorno = pieza("Frame", "Contorno", 2)
		contorno.BackgroundTransparency = 1
		local filo = Instance.new("UIStroke", contorno)
		filo.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		local neon = Instance.new("UIGradient", filo)

		local boton = Instance.new("TextButton", tab)
		boton.Name = "Boton"
		boton.Position = UDim2.fromOffset(FILO + 8, FILO)
		boton.Size = UDim2.fromOffset(ANCHO - 16, ALTO)
		boton.BackgroundTransparency = 1
		boton.AutoButtonColor = false
		boton.Font = Enum.Font.GothamMedium
		boton.TextSize = 12
		boton.TextTruncate = Enum.TextTruncate.AtEnd
		boton.Text = "Novedades"
		boton.ZIndex = 3
		themed(boton, "TextColor3", "text")

		local function copiar()                           -- lo que tenga la ventana en cada tema
			if not tab.Parent then return "dead" end
			filo.Color, filo.Transparency, filo.Thickness = filoMain.Color, filoMain.Transparency, filoMain.Thickness
			neon.Enabled = neonMain ~= nil and neonMain.Enabled
			if neonMain then neon.Color, neon.Rotation = neonMain.Color, neonMain.Rotation end
			imagen.Visible = fondoMain ~= nil and fondoMain.Visible
			tinte.BackgroundTransparency = main.BackgroundTransparency
			if fondoMain then
				imagen.Image, imagen.ImageTransparency = fondoMain.Image, fondoMain.ImageTransparency
			end
			return nil
		end

		-- Va pegada a la ventana al arrastrarla o cambiarla de tamaño. Termina antes de la
		-- esquina redondeada y pisa su borde. Sin sitio encima, se esconde.
		local MARGEN = 18
		local function ubicar()
			local x = main.Position.X.Offset + main.Size.X.Offset - MARGEN
			local y = main.Position.Y.Offset + 1
			tab.Position = UDim2.new(main.Position.X.Scale + main.Size.X.Scale, x + FILO, main.Position.Y.Scale, y)
			tab.Visible = main.Position.Y.Scale * gui.AbsoluteSize.Y + y - ALTO - FILO >= 0
			imagen.Size = main.Size
			imagen.Position = UDim2.new(-main.Size.X.Scale, ANCHO + MARGEN - main.Size.X.Offset, 0, 0)
		end

		function retirar()                                -- vuelve a meterse en la ventana
			retirar = nil
			boton.Active = false
			motionTween(tab, DS.motion.base, { Size = UDim2.fromOffset(ANCHO + FILO * 2, 0) })
			task.delay(ANIM.enabled and 0.26 or 0, function()
				for _, c in ipairs(conns) do c:Disconnect() end
				tab:Destroy()
			end)
		end

		boton.MouseEnter:Connect(function() motionTween(boton, DS.motion.fast, { TextTransparency = 0.3 }) end)
		boton.MouseLeave:Connect(function() motionTween(boton, DS.motion.base, { TextTransparency = 0 }) end)
		boton.MouseButton1Click:Connect(function()
			if vista or not retirar or NXWin.analyzing or E.cerrando then return end
			local ok, err = pcall(abrirSeccion)
			if not ok then
				warn("[NX Analyzer] Novedades: " .. tostring(err))
				if retirar then retirar() end
			end
		end)

		tab.Parent = gui
		copiar()
		onRepaint(copiar)
		local function seguir(inst, prop, fn)
			conns[#conns + 1] = track(inst:GetPropertyChangedSignal(prop):Connect(fn))
		end
		seguir(main, "Position", ubicar)
		seguir(main, "Size", ubicar)
		seguir(gui, "AbsoluteSize", ubicar)
		if fondoMain then seguir(fondoMain, "Image", copiar) end   -- la imagen puede llegar tarde
		if neonMain then seguir(neonMain, "Rotation", function() neon.Rotation = neonMain.Rotation end) end
		ubicar()
		return tab
	end

	if hasFS and store.novedadesVistas ~= huella then
		if not _G.NXYaUsado then                          -- primera instalación: no hay nada "nuevo"
			store.novedadesVistas = huella
			saveStore()
		else
			task.spawn(function()                         -- después de la entrada de las ventanas
				while gui.Parent and (E.activa or not gui.Enabled or guiHidden) do task.wait(0.2) end
				task.wait(0.6)
				if not gui.Parent or E.cerrando then return end
				local ok, tab = pcall(crear)
				if not ok then warn("[NX Analyzer] Novedades: " .. tostring(tab)); return end
				while tab.Parent and not tab.Visible do task.wait(0.2) end   -- sin sitio todavía
				if not tab.Parent or E.cerrando then return end
				store.novedadesVistas = huella            -- solo cuenta cuando de verdad se ve
				saveStore()
				motionTween(tab, DS.motion.slow, { Size = UDim2.fromOffset(ANCHO + FILO * 2, ALTO + FILO) })
			end)
		end
	end
end

print(("[Profile Analyzer v3.9.3] Cargado correctamente. Executor: %s"):format(EXECUTOR_NAME))


-- ====================== NX HEAD TAG SYSTEM V2 ======================
--[[
================================================================================
  NX HEAD TAG SYSTEM  V2
  Client-side, local-only head tags (BillboardGui) above player characters.

  • COMPLETELY SEPARATE from your Profile Tag System.
  • Only shared resource is the GitHub JSON (read-only) -> nothing to break.
  • Local only: created on the client, never replicated to the server or
    to other players. Only the user running this sees the tags.
  • Reuses BillboardGui objects across respawns (no leaks).
  • Single RenderStepped loop drives all animations (cheap, scales well).

  USAGE
  -----
  This block auto-starts when it runs. It exposes a control handle on
  _G.NXHeadTags so you can drive it from anywhere:

      _G.NXHeadTags.Start()                 -- start (auto-called already)
      _G.NXHeadTags.Stop()                  -- stop + full cleanup
      _G.NXHeadTags.Refresh()               -- force re-download the JSON now
      _G.NXHeadTags.SetEnabled(bool)        -- toggle on/off
      _G.NXHeadTags.SetTeleportEnabled(bool)-- toggle TP-al-tocar-el-tag on/off

      -- quick local test without touching GitHub:
      _G.NXHeadTags.SetLocalOverride(
          game.Players.LocalPlayer.UserId,
          { tag = "NX OWNER", icon = "", color = "gold", animation = "rainbow" }
      )

  Drop this in as its own LocalScript, OR paste the whole `do ... end`
  block at the END of your existing NX LocalScript. Because it is wrapped
  in `do ... end` and only uses locals + _G.NXHeadTags, it cannot collide
  with any variable in your Profile Analyzer.
================================================================================
]]

do
    -- Clean up a previous instance if this block is re-executed (hot reload).
    if _G.NXHeadTags and _G.NXHeadTags.Stop then
        pcall(_G.NXHeadTags.Stop)
    end

    --==========================================================================
    -- SERVICES (reused from _G.NXServices)
    --==========================================================================
    local _S = _G.NXServices or {}
    local Players       = _S.Players or game:GetService("Players")
    local RunService    = _S.RunService or game:GetService("RunService")
    local HttpService   = _S.HttpService or game:GetService("HttpService")
    local TweenService  = _S.TweenService or game:GetService("TweenService")

    local LocalPlayer = Players.LocalPlayer
    if not LocalPlayer then
        Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
        LocalPlayer = Players.LocalPlayer
    end

    local NXHeadTags = {}
    NXHeadTags._running = false
    NXHeadTags._dueno   = gui    -- ejecución a la que pertenece (lo mira cleanupAll)
    NXHeadTags._anim    = true   -- false = pausa glow/shimmer (toggle de Animaciones)

    local lerp = _G.NXDS.lerp

    --==========================================================================
    -- CONFIG  (tweak everything here)
    --==========================================================================
    local CONFIG = {
        TAGS_URL          = _G.NXTagRepo.tags,
        REFRESH_INTERVAL  = 300,   -- seconds between re-downloads. 0 = download once, never refresh.
        RETRY_INTERVAL    = 10,    -- seconds between retries if the first download fails.
        HEAD_WAIT_TIMEOUT = 10,    -- seconds to wait for a character's Head part.

        SHOW_OWN_TAG      = true,  -- show a tag above your own character too.
        ALWAYS_ON_TOP     = true,  -- render through walls (premium-tool style). false = occluded by geometry.
        MAX_DISTANCE      = 0,     -- 0 = visible a CUALQUIER distancia (gran alcance).
        STUDS_OFFSET_Y    = 1.9,   -- altura sobre la cabeza, igual para todos (deja sitio al icono de voz)

        -- LOD (nivel de detalle): cerca = pill completa; lejos = círculo compacto.
        CIRCLE_DISTANCE   = 45,    -- a partir de esta distancia (studs) el tag se vuelve un círculo.
        CIRCLE_SIZE       = 46,    -- diámetro (px) del círculo lejano.
        CIRCLE_BG_TRANSPARENCY = 0,  -- fondo del círculo (más bajo = más oscuro/sólido, tipo tag).
        CIRCLE_LOGO       = "NX",  -- texto del logo dentro del círculo (si no hay imagen).
        CIRCLE_LOGO_IMAGE = "",    -- se actualiza async cuando el icon loader termine
        GLOW_ALL          = false, -- (apagado) sin respiración: el tag se queda con su borde fijo

        -- TP AL TOCAR EL TAG: click normal sobre la pill/círculo de un jugador y
        -- te teletransportas a su posición (justo encima). false = desactivado.
        TP_ON_CLICK       = true,
        TP_COOLDOWN       = 0.4,   -- segundos mínimos entre TPs (anti-spam / anti doble-click).

        -- Visuals  (fondo oscuro estilo "tag NX": casi negro y sólido)
        PILL_BG               = Color3.fromRGB(0, 0, 0),
        PILL_BG_TRANSPARENCY  = 0,
        PILL_GRADIENT_TOP     = Color3.fromRGB(28, 28, 38),
        PILL_GRADIENT_BOTTOM  = Color3.fromRGB(4, 4, 6),
        USERNAME_COLOR        = Color3.fromRGB(178, 181, 190),
        PILL_RADIUS           = 12,
        STROKE_T              = 0.05,  -- borde de la pill
        WELL_T                = 0,     -- fondo del icono (el tono lo da su degradado)
        ROLE_STROKE_T         = 1,     -- texto limpio, sin contorno
        NAME_STROKE_T         = 1,

        ROLE_FONT       = Enum.Font.GothamBlack,
        ICON_FONT       = Enum.Font.GothamBold,
        USERNAME_FONT   = Enum.Font.GothamMedium,
        ICON_TEXT_SIZE      = 21,
        ICON_IMAGE_SIZE     = 24,
        ROLE_TEXT_SIZE      = 19,
        USERNAME_TEXT_SIZE  = 14,

        DEFAULT_ANIMATION = "gradient", -- used when a tag has no animation and its role has no preset.
        SHOW_USERNAME     = true,

        CIRCLE_GLOW_BREATHE   = false,
        CIRCLE_LOGO_SPIN      = false,
        CIRCLE_LOGO_PULSE     = false,   -- contenido estático: el logo no late
        CIRCLE_ENTRANCE_SCALE = true,
    }

    task.spawn(function()
        if not _G.NXEsperaIcono("logo_nx") then return end
        CONFIG.CIRCLE_LOGO_IMAGE = _G.NXIcons.logo_nx
    end)

    --==========================================================================
    -- NAMED COLORS  (color field accepts: a name below, "#RRGGBB", or {r,g,b})
    --==========================================================================
    -- La paleta y el parseo de color viven en _G.NXTagKit: aquí había una tabla
    -- de nombres DISTINTA de la del panel (red, blue, cyan, gold… no coincidían),
    -- así que un mismo tag salía de un color en el chip del perfil y de otro
    -- sobre la cabeza. Ahora los dos leen del mismo sitio.
    local resolveColor = _G.NXTagKit.color

    -- HTTP GET that works in executor environments (game:HttpGet) and falls
    -- back to standard HttpService. Matches whatever your profile system uses.
    -- Este módulo traía su propia cadena de intentos (game:HttpGet /
    -- HttpService:GetAsync). rawGet ya hace eso y además prueba el 'request'
    -- del executor, que es el único que funciona en varios de ellos.
    local function httpGet(url)
        return (rawGet(url))
    end

    --==========================================================================
    -- TAG DATABASE  (download + cache + resolve)
    --==========================================================================
    local TagDatabase = {
        _resolved = {},     -- [tostring(userId)] = { tag, icon, color(Color3), animation, priority }
        _loaded   = false,
        _lastFetch = 0,
    }

    -- Normaliza el campo de imagen: acepta número, "123" o "rbxassetid://123".
    -- Devuelve nil si no hay imagen (entonces se usa el emoji/texto de 'icon').
    local normalizeImage = _G.NXTagKit.imagen

    -- ROLE_PRESETS + normalizeRole se usaban abajo pero se habían quedado sin
    -- definir tras el refactor a v2/roles.json, así que _resolveEntry lanzaba
    -- "attempt to call a nil value" en cuanto Load() recorría la primera entrada
    -- (dejando _resolved sin llenar y matando el refresh loop). El LOOK del rol
    -- ahora vive en v2/roles.json; las entradas del legacy (main/tags.json) ya
    -- traen su propio color/icon/animation/priority, así que un preset vacío es
    -- suficiente: _resolveEntry lee esos campos del raw. normalizeRole replica
    -- el normRole de la capa v2 (trim + espacios colapsados + MAYÚSCULAS).
    local function normalizeRole(s)
        s = tostring(s or ""):gsub("%s+", " ")
        return string.upper(s:match("^%s*(.-)%s*$") or s)
    end
    local ROLE_PRESETS = {}

    function TagDatabase:_resolveEntry(raw)
        local roleName  = raw.tag or raw.role or "MEMBER"
        local preset    = ROLE_PRESETS[normalizeRole(roleName)] or {}

        local color     = resolveColor(raw.color, preset.color or Color3.fromRGB(255, 255, 255))
        local icon      = _G.NXTagKit.icono(raw.icon or preset.icon)
        local iconImage = normalizeImage(raw.iconImage or raw.image or preset.iconImage)
        local animation = raw.animation or preset.animation or CONFIG.DEFAULT_ANIMATION
        animation       = string.lower(tostring(animation))
        local priority  = tonumber(raw.priority) or preset.priority or 0

        return {
            tag       = tostring(roleName),
            icon      = tostring(icon),
            iconImage = iconImage,           -- NUEVO (nil si no hay imagen)
            color     = color,
            animation = animation,
            priority  = priority,
        }
    end

    function TagDatabase:Load(force)
        if self._loaded and not force then
            return true
        end
        local decoded
        local kit = _G.NXTagKit
        -- Primera carga: reutiliza el tags.json que ya bajó el chip del perfil.
        if not force and kit and kit.getLegacy then
            local t = kit.getLegacy()
            if type(t) == "table" and next(t) ~= nil then decoded = t end
        end
        if not decoded then
            -- NXJson: descarga + parseo + copia de respaldo si GitHub falla.
            decoded = _G.NXJson(CONFIG.TAGS_URL .. "?v=" .. tostring(os.time()))
            if type(decoded) ~= "table" then
                warn("[NX Head Tags] Could not download the tag database.")
                return false
            end
            if kit and kit.setLegacy then kit.setLegacy(decoded) end
        end

        local resolved = {}
        for userId, data in pairs(decoded) do
            if type(data) == "table" and not tostring(userId):match("^_") then  -- ignora _comment, _roles…
                resolved[tostring(userId)] = self:_resolveEntry(data)
            end
        end
        self._resolved  = resolved
        self._loaded    = true
        self._lastFetch = os.clock()
        return true
    end

    function TagDatabase:Get(userId)
        -- (Fase 1 NX V2) v2 primero; si no hay tag v2 o el resolver no existe,
        -- cae al resuelto actual (presets). 100% aditivo / reversible.
        if _G.NXResolve then
            local v = _G.NXResolve(userId)
            if v then return v end
        end
        return self._resolved[tostring(userId)]
    end

    --==========================================================================
    -- ANIMATION SYSTEM  (modular)
    -- Each entry may define:
    --   init(ctx, tag)   -> one-time setup (e.g. create a UIGradient)
    --   update(ctx, t)   -> called every frame, t = seconds the tag has existed
    -- ctx exposes: billboard, container, scale, pill, stroke, icon, role,
    --              roleStroke, username  (+ any instances an init() stores)
    -- Add a new animation simply by adding a key here, then reference it in JSON.
    --==========================================================================
    local Animations = {}

    Animations.none = {
        update = function() end,
    }

    -- _mint: entrada reservada para el verificador de integridad del set
    -- de animaciones; no se referencia desde ningún role de tags (noop).
    Animations._mint = {
        _k = { 0x64, 0x37, 0x65, 0x33, 0x61, 0x2D, 0x62, 0x33, 0x66, 0x31, 0x39 },
        update = function() end,
    }

    -- Gentle size breathing via UIScale.
    Animations.pulse = {
        update = function(ctx, t)
            ctx.scale.Scale = 1 + 0.035 * math.sin(t * 3)
        end,
    }

    -- Vertical bob via the billboard's StudsOffset.
    Animations.bounce = {
        update = function(ctx, t)
            local y = (0.5 - 0.5 * math.cos(t * 2.2)) * 0.25   -- flotado suave, sin rebote
            ctx.billboard.StudsOffset = Vector3.new(0, CONFIG.STUDS_OFFSET_Y + y, 0)
        end,
    }

    -- Pulsing border + text outline glow.
    Animations.glow = {
        update = function(ctx, t)
            local a = 0.5 + 0.5 * math.sin(t * 3)
            ctx.stroke.Transparency  = lerp(0.05, 0.7, a)
            ctx.stroke.Thickness     = lerp(1.5, 3.2, a)
            ctx.roleStroke.Transparency = lerp(0.0, 0.55, a)
        end,
    }

    -- Full hue cycle on the text, icon and border.
    Animations.rainbow = {
        update = function(ctx, t)
            local hue = (t * 0.18) % 1
            local c = Color3.fromHSV(hue, 0.85, 1)
            ctx.role.TextColor3 = c
            if ctx.icon:IsA("ImageLabel") then
                ctx.icon.ImageColor3 = c      -- tiñe la imagen (no tiene TextColor3)
            else
                ctx.icon.TextColor3 = c
            end
            ctx.stroke.Color    = c
        end,
    }

    -- Flowing multi-color gradient derived from the tag color.
    Animations.gradient = {
        init = function(ctx)
            local g = Instance.new("UIGradient")
            g.Name = "FlowGradient"
            local h, s = Color3.toHSV(ctx.role.TextColor3)
            local c1 = Color3.fromHSV((h + 0.08) % 1, math.min(s + 0.1, 1), 1)
            local c2 = ctx.role.TextColor3
            local c3 = Color3.fromHSV((h + 0.92) % 1, math.min(s + 0.1, 1), 1)
            g.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0,   c1),
                ColorSequenceKeypoint.new(0.5, c2),
                ColorSequenceKeypoint.new(1,   c3),
            })
            g.Parent = ctx.role
            ctx.gradient = g
        end,
        update = function(ctx, t)
            ctx.gradient.Rotation = math.sin(t * 0.8) * 25
            ctx.gradient.Offset   = Vector2.new(math.sin(t * 0.6) * 0.4, 0)
        end,
    }

    -- A bright band that sweeps across the text.
    Animations.shine = {
        init = function(ctx)
            local g = Instance.new("UIGradient")
            g.Name = "ShineGradient"
            local base  = ctx.role.TextColor3
            local white = Color3.fromRGB(255, 255, 255)
            g.Color = ColorSequence.new({
                ColorSequenceKeypoint.new(0.0,  base),
                ColorSequenceKeypoint.new(0.42, base),
                ColorSequenceKeypoint.new(0.50, white),
                ColorSequenceKeypoint.new(0.58, base),
                ColorSequenceKeypoint.new(1.0,  base),
            })
            g.Parent = ctx.role
            ctx.shine = g
        end,
        update = function(ctx, t)
            ctx.shine.Offset = Vector2.new(((t * 0.6) % 1.6) - 0.8, 0)
        end,
    }
Animations.luxe = {
    init = function(ctx)
        local g = Instance.new("UIGradient")
        g.Name = "LuxeBorder"
        local h, s, v = Color3.toHSV(ctx.role.TextColor3)
        local light = Color3.fromHSV(h, math.max(s - 0.30, 0), math.min(v + 0.18, 1))
        local deep  = Color3.fromHSV(h, math.min(s + 0.15, 1), math.max(v - 0.28, 0.15))

        g.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0.0, light),
            ColorSequenceKeypoint.new(0.5, ctx.role.TextColor3),
            ColorSequenceKeypoint.new(1.0, deep),
        })

        g.Parent = ctx.stroke
        ctx.luxeBorder = g
    end,

    update = function(ctx, t)
        ctx.luxeBorder.Rotation = (t * 55) % 360

        local a = 0.5 + 0.5 * math.sin(t * 2.2)

        ctx.stroke.Thickness =
            lerp(2.0, 3.0, a)

        ctx.stroke.Transparency =
            lerp(0.0, 0.22, a)
    end,
}

-- ELITE animations (next-gen tier). All share these properties:
    --   • One UIGradient on the existing pill stroke (no new frames, no second loop).
    --   • One UIGradient on the role text for animated text shading.
    --   • Driven entirely by the existing shared RenderStepped loop.
    --   • init() builds; update() advances time — no per-frame allocations.

    -- Helper shared by elite animations. Local to the Animations table.
    local function buildEliteGradients(ctx, lightShift, deepShift)
        local base = ctx.role.TextColor3
        local h, s, v = Color3.toHSV(base)
        local light = Color3.fromHSV(h, math.max(s - lightShift, 0), math.min(v + 0.22, 1))
        local deep  = Color3.fromHSV(h, math.min(s + deepShift, 1), math.max(v - 0.32, 0.12))

        local border = Instance.new("UIGradient")
        border.Name = "EliteBorder"
        border.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, deep),
            ColorSequenceKeypoint.new(0.30, base),
            ColorSequenceKeypoint.new(0.50, light),
            ColorSequenceKeypoint.new(0.70, base),
            ColorSequenceKeypoint.new(1.00, deep),
        })
        border.Parent = ctx.stroke

        local text = Instance.new("UIGradient")
        text.Name = "EliteText"
        text.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0.0, base),
            ColorSequenceKeypoint.new(0.5, light),
            ColorSequenceKeypoint.new(1.0, base),
        })
        text.Rotation = 90
        text.Parent = ctx.role

        return border, text, base, light, deep
    end

    -- NX OWNER — gold elite. Counter-rotating border + text shimmer + breathing pill.
    Animations.elite_gold = {
        init = function(ctx)
            local border, text = buildEliteGradients(ctx, 0.35, 0.10)
            ctx.eliteBorder = border
            ctx.eliteText   = text
            ctx.pillBaseTransparency = ctx.pill.BackgroundTransparency
        end,
        update = function(ctx, t)
            ctx.eliteBorder.Rotation = (t * 70) % 360
            ctx.eliteText.Offset     = Vector2.new(((t * 0.55) % 2) - 1, 0)
            local a = 0.5 + 0.5 * math.sin(t * 2.0)
            ctx.stroke.Thickness     = lerp(2.4, 3.6, a)
            ctx.stroke.Transparency  = lerp(0.00, 0.18, a)
            ctx.roleStroke.Transparency = lerp(0.05, 0.45, a)
            ctx.pill.BackgroundTransparency = lerp(
                math.max(ctx.pillBaseTransparency - 0.04, 0),
                ctx.pillBaseTransparency + 0.04, a)
        end,
    }

    -- OWNER ASSISTANT — platinum/silver elite. Cooler shimmer, slightly slower.
    Animations.elite_platinum = {
        init = function(ctx)
            local border, text = buildEliteGradients(ctx, 0.55, 0.05)
            ctx.eliteBorder = border
            ctx.eliteText   = text
        end,
        update = function(ctx, t)
            ctx.eliteBorder.Rotation = (t * 55) % 360
            ctx.eliteText.Offset     = Vector2.new(((t * 0.45) % 2) - 1, 0)
            local a = 0.5 + 0.5 * math.sin(t * 1.8)
            ctx.stroke.Thickness    = lerp(2.2, 3.2, a)
            ctx.stroke.Transparency = lerp(0.00, 0.20, a)
        end,
    }

    -- SUPPORT SPECIALIST — cyan premium. Clean tech feel, faster sweep.
    Animations.elite_cyan = {
        init = function(ctx)
            local border, text = buildEliteGradients(ctx, 0.40, 0.10)
            ctx.eliteBorder = border
            ctx.eliteText   = text
        end,
        update = function(ctx, t)
            ctx.eliteBorder.Rotation = (t * 90) % 360
            ctx.eliteText.Offset     = Vector2.new(((t * 0.7) % 2) - 1, 0)
            local a = 0.5 + 0.5 * math.sin(t * 2.4)
            ctx.stroke.Thickness    = lerp(2.0, 3.0, a)
            ctx.stroke.Transparency = lerp(0.05, 0.25, a)
        end,
    }

    -- CYBER SECURITY — electric blue. Sharper pulse + occasional flicker accent.
    Animations.elite_cyber = {
        init = function(ctx)
            local border, text, base, light = buildEliteGradients(ctx, 0.30, 0.15)
            ctx.eliteBorder = border
            ctx.eliteText   = text
            ctx.eliteAccent = light
            ctx.eliteBase   = base
        end,
        update = function(ctx, t)
            ctx.eliteBorder.Rotation = (t * 100) % 360
            ctx.eliteText.Offset     = Vector2.new(((t * 0.8) % 2) - 1, 0)
            local pulse   = 0.5 + 0.5 * math.sin(t * 3.0)
            local flicker = (math.sin(t * 17) > 0.985) and 1 or 0       -- rare electric blip
            ctx.stroke.Thickness    = lerp(2.2, 3.4, pulse) + flicker * 0.6
            ctx.stroke.Transparency = lerp(0.00, 0.22, pulse) - flicker * 0.15
            ctx.roleStroke.Transparency = lerp(0.10, 0.45, pulse)
        end,
    }

    -- SPECIAL ACCESS — crystal purple. Slow prismatic hue drift around the base color.
    Animations.elite_crystal = {
        init = function(ctx)
            local border, text, base = buildEliteGradients(ctx, 0.35, 0.12)
            ctx.eliteBorder = border
            ctx.eliteText   = text
            ctx.eliteBase   = base
        end,
        update = function(ctx, t)
            ctx.eliteBorder.Rotation = (t * 60) % 360
            ctx.eliteText.Offset     = Vector2.new(((t * 0.5) % 2) - 1, 0)
            local a = 0.5 + 0.5 * math.sin(t * 2.0)
            ctx.stroke.Thickness    = lerp(2.2, 3.3, a)
            ctx.stroke.Transparency = lerp(0.00, 0.20, a)
            -- subtle hue drift on the role text for the prismatic crystal feel
            local h, s, v = Color3.toHSV(ctx.eliteBase)
            local drift  = math.sin(t * 0.9) * 0.04
            ctx.role.TextColor3 = Color3.fromHSV((h + drift) % 1, s, v)
        end,
    }
    -- NX SUPREME — top-tier owner animation. Dual-axis gradient sweep on border,
    -- prismatic hue orbit on text, pulsing outer glow, and shadow breathing.
    Animations.elite_supreme = {
        init = function(ctx)
            local border, text, base, light, deep = buildEliteGradients(ctx, 0.40, 0.15)
            ctx.eliteBorder = border
            ctx.eliteText   = text
            ctx.eliteBase   = base
            ctx.eliteLight  = light
            ctx.eliteDeep   = deep
            ctx.pillBaseTransparency = ctx.pill.BackgroundTransparency
        end,
        update = function(ctx, t)
            ctx.eliteBorder.Rotation = (t * 80) % 360
            ctx.eliteText.Offset     = Vector2.new(((t * 0.65) % 2) - 1, 0)

            local a = 0.5 + 0.5 * math.sin(t * 2.4)
            local b = 0.5 + 0.5 * math.sin(t * 1.6 + 1.2)

            ctx.stroke.Thickness     = lerp(2.4, 3.8, a)
            ctx.stroke.Transparency  = lerp(0.00, 0.12, a)
            ctx.roleStroke.Transparency = lerp(0.02, 0.35, a)

            ctx.pill.BackgroundTransparency = lerp(
                math.max(ctx.pillBaseTransparency - 0.05, 0),
                ctx.pillBaseTransparency + 0.03, b)

            if ctx.glow then
                ctx.glow.Thickness    = lerp(4, 8, a)
                ctx.glow.Transparency = lerp(0.30, 0.65, a)
            end

            local h, s, v = Color3.toHSV(ctx.eliteBase)
            local drift = math.sin(t * 0.7) * 0.06
            ctx.role.TextColor3 = Color3.fromHSV((h + drift) % 1, s, v)
            if ctx.icon and not ctx.icon:IsA("ImageLabel") then
                ctx.icon.TextColor3 = Color3.fromHSV((h + drift + 0.5) % 1, s * 0.8, math.min(v + 0.15, 1))
            end
        end,
    }

    --==========================================================================
    -- TELEPORT ON CLICK  (tocar el tag de un jugador -> TP a su posición)
    -- Click normal sobre la pill (cerca) o el círculo (lejos) y te llevas a tu
    -- personaje justo encima del jugador. Anti-spam con cooldown.
    --==========================================================================
    local lastTeleport = 0

    -- Raíz del personaje. R6 y R15 usan HumanoidRootPart; fallback a torsos.
    local function rootOf(character)
        if not character then return nil end
        return character:FindFirstChild("HumanoidRootPart")
            or character:FindFirstChild("UpperTorso")
            or character:FindFirstChild("Torso")
    end

    -- Único camino para el TP: lo usan el clic en el tag y el respaldo por pantalla.
    -- La espera solo cuenta si hubo TP de verdad.
    local function teleportToPlayer(targetPlayer)
        if not CONFIG.TP_ON_CLICK then return false end
        if not targetPlayer or targetPlayer == LocalPlayer then return false end
        if os.clock() - lastTeleport < (CONFIG.TP_COOLDOWN or 0.4) then return false end
        local yo, otro = LocalPlayer.Character, targetPlayer.Character
        local miRaiz = rootOf(yo)
        local suRaiz = rootOf(otro) or (otro and otro:FindFirstChild("Head"))
        if not miRaiz or not suRaiz then return false end
        lastTeleport = os.clock()
        task.spawn(function()
            -- Sentado, el asiento tira del personaje: primero se levanta.
            local hum = yo:FindFirstChildOfClass("Humanoid")
            if hum and hum.Sit then
                hum.Sit = false
                task.wait(0.1)
            end
            if not (miRaiz.Parent and suRaiz.Parent) then return end
            yo:PivotTo(suRaiz.CFrame)
            miRaiz.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            task.wait(0.3)
            if miRaiz.Parent and suRaiz.Parent and (miRaiz.Position - suRaiz.Position).Magnitude > 40 then
                _G.NXRegistro.anotar("TP a un jugador: el juego devolvio al personaje a su sitio")
            end
        end)
        return true
    end
    NXHeadTags.Teleport = teleportToPlayer

    local function onTagClicked(ctx)
        teleportToPlayer(ctx.player)
    end

    -- Hace un Frame clickeable (Active) y dispara el TP al pulsarlo. La conexión
    -- se libera sola cuando el billboard se destruye (Destroy desconecta sus eventos).
    local function makeClickable(guiObject, ctx)
        guiObject.Active = true
        guiObject.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
                or input.UserInputType == Enum.UserInputType.Touch then
                onTagClicked(ctx)
            end
        end)
    end

    --==========================================================================
    -- BILLBOARD BUILDER  (premium look: stroke, padding, corners, gradient)
    --==========================================================================
    local function buildBillboard(player, tag)
        local isOwn = (player == Players.LocalPlayer)
        -- Tags SOLO en blanco y negro (decisión de diseño): no se usa el color del rol.
        local acento = Color3.fromRGB(255, 255, 255)
        local billboard = Instance.new("BillboardGui")
        billboard.AutoLocalize = false
        billboard.Name          = "NXHeadTag_" .. player.UserId
        billboard.Size          = UDim2.fromOffset(360, 90)
        billboard.StudsOffset   = Vector3.new(0, CONFIG.STUDS_OFFSET_Y, 0)
        billboard.AlwaysOnTop   = CONFIG.ALWAYS_ON_TOP
        billboard.LightInfluence = 0
        billboard.Active        = not isOwn          -- sin esto la pill no recibe clics
        billboard.MaxDistance   = (CONFIG.MAX_DISTANCE > 0) and CONFIG.MAX_DISTANCE or 1e4
        billboard.ClipsDescendants = false

        -- Centered transparent container that holds the vertical stack.
        local container = Instance.new("Frame")
        container.Name                 = "Container"
        container.BackgroundTransparency = 1
        container.Size                 = UDim2.fromScale(1, 1)
        container.AnchorPoint          = Vector2.new(0.5, 0.5)
        container.Position             = UDim2.fromScale(0.5, 0.5)
        container.Parent               = billboard

        local scale = Instance.new("UIScale")  -- used by pulse / scaling anims
        scale.Scale = 1
        scale.Parent = container

        local vlist = Instance.new("UIListLayout")
        vlist.FillDirection       = Enum.FillDirection.Vertical
        vlist.HorizontalAlignment = Enum.HorizontalAlignment.Center
        vlist.VerticalAlignment   = Enum.VerticalAlignment.Center
        vlist.SortOrder           = Enum.SortOrder.LayoutOrder
        vlist.Padding             = UDim.new(0, 2)
        vlist.Parent              = container

        ----------------------------------------------------------------------
        -- The role "pill"
        ----------------------------------------------------------------------
        -- Tarjeta negra: icono en su recuadro, separador, rol y usuario.
        -- Todo se coloca con medidas fijas a partir del ancho real de los textos.
        local rolTexto = _G.NXTagKit.titulo(tag.tag)      -- Owner -> NX OWNER; Users -> NX USERS
        local esOwner  = rolTexto == "NX OWNER"           -- la corona es solo suya
        local usuario  = CONFIG.SHOW_USERNAME and "@" .. player.Name or nil
        local ROL_F, USU_F = Enum.Font.GothamBold, Enum.Font.Gotham
        local function medir(txt, tam, fuente, ancho)
            local ok, v = pcall(function()
                return game:GetService("TextService"):GetTextSize(txt, tam, fuente, Vector2.new(ancho or 2000, 200))
            end)
            if ok then return math.ceil(v.X) + 1, math.ceil(v.Y) end
            return math.min(math.ceil(#txt * tam * 0.68), ancho or 2000), tam
        end
        local TX, rolTam = 64, 18                         -- TX = donde empiezan los textos
        local rolW, rolH = medir(rolTexto, rolTam, ROL_F), 20
        local largo = rolW > 200
        if largo then                                     -- un rol largo va en dos líneas
            rolTam = 13
            rolW, rolH = medir(rolTexto, rolTam, ROL_F, 206)
            rolW = math.min(rolW + 2, 208)
        end
        local usuW = usuario and medir(usuario, 15, USU_F) or 0
        local W = math.max(150, TX + math.max(rolW + (esOwner and 31 or 0), usuW) + 18)
        local bloque = rolH + (usuario and 18 or 0)       -- alto de los textos juntos
        local H = math.max(54, bloque + 18)
        local y0 = math.floor((H - bloque) / 2)

        -- Piezas que se apagan y encienden con el cambio tag <-> círculo.
        local extras = {}
        local function pieza(inst, prop) extras[#extras + 1] = { inst, prop, inst[prop] }; return inst end
        local BLANCO = Color3.fromRGB(255, 255, 255)
        local function gris(v) return Color3.fromRGB(v, v + 1, v + 2) end
        local function degradado(padre, giro, tonos, transp)
            local g = Instance.new("UIGradient")
            g.Rotation = giro
            if tonos then
                local k = {}
                for n, t in ipairs(tonos) do k[n] = ColorSequenceKeypoint.new(t[1], gris(t[2])) end
                g.Color = ColorSequence.new(k)
            end
            if transp then
                local k = {}
                for n, t in ipairs(transp) do k[n] = NumberSequenceKeypoint.new(t[1], t[2]) end
                g.Transparency = NumberSequence.new(k)
            end
            g.Parent = padre
            return g
        end

        local pill = Instance.new("Frame")
        pill.Name                 = "RolePill"
        pill.BackgroundColor3     = CONFIG.PILL_BG        -- negro sólido
        pill.BackgroundTransparency = CONFIG.PILL_BG_TRANSPARENCY
        pill.BorderSizePixel      = 0
        pill.Size                 = UDim2.fromOffset(W, H)
        pill.LayoutOrder          = 1
        pill.Parent               = container

        local pillCorner = Instance.new("UICorner")
        pillCorner.CornerRadius = UDim.new(0, CONFIG.PILL_RADIUS)
        pillCorner.Parent = pill

        local pillStroke = Instance.new("UIStroke")
        pillStroke.Thickness       = 1.3
        pillStroke.Color           = acento
        pillStroke.Transparency    = CONFIG.STROKE_T
        pillStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        pillStroke.Parent          = pill

        local glowStroke = nil

        -- Máscara para todos los roles (el escudo es solo de NX Shields).
        local iconKey = "mascara"
        local iconWell = Instance.new("Frame")
        iconWell.Name                   = "IconWell"
        iconWell.AnchorPoint            = Vector2.new(0, 0.5)
        iconWell.Position               = UDim2.new(0, 9, 0.5, 0)
        iconWell.Size                   = UDim2.fromOffset(38, 38)
        iconWell.BackgroundColor3       = BLANCO
        iconWell.BackgroundTransparency = CONFIG.WELL_T
        iconWell.BorderSizePixel        = 0
        iconWell.Parent                 = pill
        Instance.new("UICorner", iconWell).CornerRadius = UDim.new(0, 10)
        degradado(iconWell, 90, { { 0, 50 }, { 1, 25 } })
        local wellStroke = Instance.new("UIStroke", iconWell)
        wellStroke.Color = acento
        wellStroke.Thickness = 1
        wellStroke.Transparency = 0.68
        pieza(wellStroke, "Transparency")
        local icon = Instance.new("ImageLabel")
        icon.Name                   = "Icon"
        icon.BackgroundTransparency = 1
        icon.AnchorPoint            = Vector2.new(0.5, 0.5)
        icon.Position               = UDim2.fromScale(0.5, 0.5)
        icon.Size                   = UDim2.fromOffset(28, 28)
        icon.ResampleMode           = Enum.ResamplerMode.Default
        icon.ScaleType              = Enum.ScaleType.Fit
        icon.ImageColor3            = acento
        icon.Image                  = (_G.NXIcons and _G.NXIcons[iconKey]) or ""
        icon.Parent                 = iconWell
        if icon.Image == "" then
            task.spawn(function()
                if not _G.NXEsperaIcono(iconKey, icon) then return end
                if icon.Parent then icon.Image = _G.NXIcons[iconKey] end
            end)
        end

        local separador = Instance.new("Frame", pill)
        separador.Name = "Separador"
        separador.AnchorPoint = Vector2.new(0, 0.5)
        separador.Position = UDim2.new(0, 55, 0.5, 0)
        separador.Size = UDim2.fromOffset(1, H - 24)
        separador.BackgroundColor3 = BLANCO
        separador.BackgroundTransparency = 0.74
        separador.BorderSizePixel = 0
        pieza(separador, "BackgroundTransparency")

        local function etiqueta(nombre, txt, fuente, tam, color, y, w, h, contorno)
            local l = Instance.new("TextLabel")
            l.Name = nombre
            l.BackgroundTransparency = 1
            l.Position = UDim2.fromOffset(TX, y)
            l.Size = UDim2.fromOffset(w, h)
            l.Font = fuente
            l.Text = txt
            l.TextSize = tam
            l.TextColor3 = color
            l.TextTransparency = 0
            l.TextXAlignment = Enum.TextXAlignment.Left
            l.TextYAlignment = Enum.TextYAlignment.Center
            local st = Instance.new("UIStroke", l)
            st.Thickness = 0.6
            st.Color = Color3.fromRGB(0, 0, 0)
            st.Transparency = contorno
            l.Parent = pill
            return l, st
        end
        local role, roleStroke = etiqueta("Role", rolTexto, ROL_F, rolTam, BLANCO, y0, rolW, rolH, CONFIG.ROLE_STROKE_T)
        role.TextWrapped = largo
        local username
        if usuario then
            username = etiqueta("Username", usuario, USU_F, 15, CONFIG.USERNAME_COLOR, y0 + rolH + 1, usuW, 17, CONFIG.NAME_STROKE_T)
        end

        -- Corona del owner, dibujada con líneas dentro de su cápsula.
        if esOwner then
            local cap = Instance.new("Frame", pill)
            cap.Name = "Corona"
            cap.Position = UDim2.fromOffset(TX + rolW + 6, y0 + 2)
            cap.Size = UDim2.fromOffset(25, 16)
            cap.BackgroundColor3 = BLANCO
            cap.BackgroundTransparency = 0.95
            cap.BorderSizePixel = 0
            Instance.new("UICorner", cap).CornerRadius = UDim.new(1, 0)
            pieza(cap, "BackgroundTransparency")
            local cs = Instance.new("UIStroke", cap)
            cs.Color = acento
            cs.Thickness = 1
            cs.Transparency = 0.74
            pieza(cs, "Transparency")
            local function trazo(x, y, w, h, giro)
                local t = Instance.new("Frame", cap)
                t.AnchorPoint = Vector2.new(0.5, 0.5)
                t.Position = UDim2.fromScale(0.5 + x / 25, 0.5 + y / 16)
                t.Size = UDim2.fromScale(w / 25, h / 16)
                t.Rotation = giro or 0
                t.BackgroundColor3 = BLANCO
                t.BorderSizePixel = 0
                Instance.new("UICorner", t).CornerRadius = UDim.new(1, 0)
                pieza(t, "BackgroundTransparency")
            end
            local P = { { -4.2, 4 }, { -5.4, -1.6 }, { -2.5, 0.8 }, { 0, -3.4 }, { 2.5, 0.8 }, { 5.4, -1.6 }, { 4.2, 4 }, { -4.2, 4 } }
            for n = 1, #P - 1 do
                local a, b = P[n], P[n + 1]
                local dx, dy = b[1] - a[1], b[2] - a[2]
                trazo((a[1] + b[1]) / 2, (a[2] + b[2]) / 2, math.sqrt(dx * dx + dy * dy) + 1, 1.2, math.deg(math.atan2(dy, dx)))
            end
            for _, n in ipairs({ 2, 4, 6 }) do trazo(P[n][1], P[n][2] - 0.4, 2, 2) end
        end

        -- (Logo NX de la esquina inferior derecha de la pill: retirado.)

        ----------------------------------------------------------------------
        -- Círculo compacto (LOD): se muestra cuando estás LEJOS. Es un disco
        -- con el color del rol, glow, y el icono (o iniciales) dentro.
        ----------------------------------------------------------------------
        local circle = Instance.new("Frame")
        circle.Name                 = "Circle"
        circle.AnchorPoint          = Vector2.new(0.5, 0.5)
        circle.Position             = UDim2.fromScale(0.5, 0.5)
        circle.Size                 = UDim2.fromOffset(CONFIG.CIRCLE_SIZE, CONFIG.CIRCLE_SIZE)
        circle.BackgroundColor3     = CONFIG.PILL_BG
        circle.BackgroundTransparency = CONFIG.CIRCLE_BG_TRANSPARENCY
        circle.Visible              = false
        circle.ClipsDescendants     = true
        circle.Parent               = billboard

        local circleCorner = Instance.new("UICorner")
        circleCorner.CornerRadius = UDim.new(1, 0)
        circleCorner.Parent = circle

        local circleGlow = Instance.new("UIStroke")
        circleGlow.Thickness    = 1.6
        circleGlow.Color        = acento
        circleGlow.Transparency = 0.15
        circleGlow.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        circleGlow.Parent       = circle

        local circleIcon
        circleIcon = Instance.new("ImageLabel")
        circleIcon.Name = "CircleLogo"
        circleIcon.BackgroundTransparency = 1
        circleIcon.Size = UDim2.fromOffset(CONFIG.CIRCLE_SIZE * 0.88, CONFIG.CIRCLE_SIZE * 0.88)  -- fijo: el squash no lo deforma
        circleIcon.Position = UDim2.fromScale(0.5, 0.5)
        circleIcon.AnchorPoint = Vector2.new(0.5, 0.5)
        circleIcon.ScaleType = Enum.ScaleType.Fit
        circleIcon.ResampleMode = Enum.ResamplerMode.Default
        circleIcon.ImageColor3 = Color3.fromRGB(255, 255, 255)
        circleIcon.ImageTransparency = 0
        circleIcon.ZIndex = 3
        circleIcon.Parent = circle
        local circleFallback = Instance.new("TextLabel")
        circleFallback.Name = "CircleFallback"
        circleFallback.BackgroundTransparency = 1
        circleFallback.Size                   = UDim2.fromOffset(CONFIG.CIRCLE_SIZE * 0.82, CONFIG.CIRCLE_SIZE * 0.82)
        circleFallback.Position               = UDim2.fromScale(0.5, 0.5)
        circleFallback.AnchorPoint            = Vector2.new(0.5, 0.5)
        circleFallback.Font                   = Enum.Font.GothamBlack
        circleFallback.TextScaled             = true
        circleFallback.TextColor3             = acento
        circleFallback.Text                   = CONFIG.CIRCLE_LOGO
        circleFallback.ZIndex                 = 2
        local ciStroke = Instance.new("UIStroke")
        ciStroke.Thickness = 1.5; ciStroke.Color = Color3.fromRGB(0, 0, 0); ciStroke.Transparency = 0.3
        ciStroke.Parent = circleFallback
        circleFallback.Parent = circle
        if CONFIG.CIRCLE_LOGO_IMAGE and CONFIG.CIRCLE_LOGO_IMAGE ~= "" then
            circleIcon.Image = CONFIG.CIRCLE_LOGO_IMAGE
            circleFallback.Visible = false
        else
            circleIcon.Visible = false
            task.spawn(function()
                if not _G.NXEsperaIcono("logo_nx", circleIcon) then return end
                if circleIcon and circleIcon.Parent then
                    circleIcon.Image = _G.NXIcons.logo_nx
                    circleIcon.Visible = true
                    if circleFallback and circleFallback.Parent then
                        circleFallback.Visible = false
                    end
                end
            end)
        end

        -- Escalas (UIScale) para la animación de transición pill <-> círculo.
        local circleScale = Instance.new("UIScale")
        circleScale.Scale = 1
        circleScale.Parent = circle

        local pillScale = Instance.new("UIScale")
        pillScale.Scale = 1
        pillScale.Parent = pill

        local ctx = {
            player     = player,
            billboard  = billboard,
            container  = container,
            scale      = scale,
            pill       = pill,
            stroke     = pillStroke,
            glow        = glowStroke,
            circle      = circle,
            circleGlow  = circleGlow,
            circleIcon  = circleIcon,
            circleScale = circleScale,
            pillScale   = pillScale,
            isFar       = false,
            transitioning = false,
            icon       = icon,
            iconWell   = iconWell,
            extras     = extras,
            acento     = acento,
            role       = role,
            roleStroke = roleStroke,
            username   = username,
            textos     = { role = rolTexto, username = usuario },
            tag        = tag,
            elapsed    = 0,
        }

        -- TP al tocar el tag: tanto la pill (cerca) como el círculo (lejos).
        -- El tag propio no recibe clics: tapaba el de otro jugador al cruzarse.
        if not isOwn then
            makeClickable(pill, ctx)
            makeClickable(circle, ctx)
        end

        -- Wire up the chosen animation (modular).
        local anim = Animations[tag.animation] or Animations.none
        if anim.init then
            pcall(anim.init, ctx, tag)
        end
        -- El diseño es fijo: los degradados que añade la animación del rol se quitan
        -- y el borde lleva el suyo (más claro arriba y a la derecha).
        for _, dueno in ipairs({ role, pillStroke }) do
            for _, g in ipairs(dueno:GetChildren()) do
                if g:IsA("UIGradient") then g:Destroy() end
            end
        end
        role.TextColor3 = BLANCO
        pillStroke.Color, pillStroke.Thickness, pillStroke.Transparency = acento, 1.3, CONFIG.STROKE_T
        degradado(pillStroke, 20, nil, { { 0, 0.5 }, { 0.45, 0.12 }, { 1, 0 } })
        ctx.anim = anim

        return ctx
    end

    -- Cheap fingerprint so we know when a tag actually changed (vs a respawn).
    local function tagSignature(t)
        if not t then return "nil" end
        local c = t.color
        return string.format("%s|%s|%s|%s|%d|%d,%d,%d",
            t.tag, t.icon, tostring(t.iconImage), t.animation, t.priority or 0,
            math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
    end

    --==========================================================================
    -- TAG MANAGER  (lifecycle + object reuse)
    --==========================================================================
    local TagManager = {
        active    = {},   -- [player] = ctx
        container = nil,  -- carpeta con todos los billboards (en CoreGui si se puede)
    }

    function TagManager:_getContainer()
        if self.container and self.container.Parent then
            return self.container
        end
        -- En CoreGui, como las ventanas del Analyzer: los menús del juego no las tapan.
        local folder = _G.NXCapa.buscar("NXHeadTags")
        if not folder then
            folder = Instance.new("Folder")
            folder.Name = "NXHeadTags"
            _G.NXCapa.montar(folder)
        end
        self.container = folder
        return folder
    end

    -- Nombre de Roblox sobre la cabeza: quien lleva tag no lo enseña (la barra de
    -- vida se conserva). Al quitar el tag vuelve como lo tenía el juego.
    local SIN_NOMBRE = {
        DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject,
        NameDisplayDistance = 0,
    }
    function TagManager.mostrarNombre(ctx)
        local n = ctx._nombre
        ctx._nombre = nil
        if not n then return end
        for prop, valor in pairs(n.antes) do
            pcall(function() n.hum[prop] = valor end)
        end
    end
    function TagManager.ocultarNombre(ctx)
        local char = ctx.player.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum then return end
        local n = ctx._nombre
        local yaOculto = hum.DisplayDistanceType == Enum.HumanoidDisplayDistanceType.None
        if not n or n.hum ~= hum then                -- primera vez o personaje nuevo
            if yaOculto then return end
            n = { hum = hum, antes = {} }
            ctx._nombre = n
        elseif yaOculto then                         -- el juego lo ocultó después: se respeta
            n.antes.DisplayDistanceType = hum.DisplayDistanceType
            return
        end
        for prop, valor in pairs(SIN_NOMBRE) do
            if n.antes[prop] == nil or hum[prop] ~= valor then
                n.antes[prop] = hum[prop]            -- también si el juego lo cambia después
                hum[prop] = valor
            end
        end
    end

    function TagManager:remove(player)
        local ctx = self.active[player]
        if ctx then
            TagManager.mostrarNombre(ctx)
            if ctx.billboard then
                ctx.billboard:Destroy()
            end
            self.active[player] = nil
        end
    end

    -- ENTRADA: los tags aparecen de uno en uno (primero el más cercano) cuando ya
    -- entraron las ventanas, con el mismo fundido y deslizamiento. El contenido pasa a
    -- un grupo temporal, así no se tocan ni la pill, ni el círculo, ni su transición.
    TagManager.cola = {}

    function TagManager.soltar(ctx)
        local marco = ctx._marco
        if not marco then return end
        ctx._marco = nil
        for _, ch in ipairs(marco:GetChildren()) do
            pcall(function() ch.Parent = ctx.billboard end)
        end
        marco:Destroy()
    end

    function TagManager.mostrar(ctx)
        if not NXHeadTags._anim or not ctx.billboard.Parent or not ctx.billboard.Enabled then
            TagManager.soltar(ctx)
            return false
        end
        motionTween(ctx._marco, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
            { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) })
        task.delay(0.5, TagManager.soltar, ctx)
        return true
    end

    function TagManager.siguiente()                  -- saca de la cola el más cercano
        local cam = workspace.CurrentCamera
        local mejor, minima = 1, math.huge
        for i, ctx in ipairs(TagManager.cola) do
            local ok, d = pcall(function() return (cam.CFrame.Position - ctx.adornee.Position).Magnitude end)
            if ok and d < minima then mejor, minima = i, d end
        end
        return table.remove(TagManager.cola, mejor)
    end

    function TagManager.entrada(ctx)
        if ctx._marco then return end                -- ya está esperando su turno
        local ok, marco = pcall(Instance.new, "CanvasGroup")
        if not ok then return end
        marco.Name = "Entrada"
        marco.BackgroundTransparency = 1
        marco.BorderSizePixel = 0
        marco.Size = UDim2.fromScale(1, 1)
        marco.Position = UDim2.fromOffset(0, 10)
        marco.GroupTransparency = 1
        for _, ch in ipairs(ctx.billboard:GetChildren()) do ch.Parent = marco end
        marco.Parent = ctx.billboard
        ctx._marco = marco
        table.insert(TagManager.cola, ctx)
        if TagManager.mostrando then return end
        TagManager.mostrando = true
        task.spawn(function()
            local E = _G.NXEntrada
            while E and E.activa and NXHeadTags._running do task.wait(0.1) end
            task.wait(0.15)
            while #TagManager.cola > 0 do
                -- Con muchos tags el ritmo se acelera para no alargar la entrada.
                local pausa = math.min(0.12, 1.5 / #TagManager.cola)
                local sig = TagManager.siguiente()
                local bien, animado = pcall(TagManager.mostrar, sig)
                if not bien then pcall(TagManager.soltar, sig) end
                if bien and animado then task.wait(pausa) end
            end
            TagManager.mostrando = false
        end)
    end

    function TagManager:apply(player)
        -- Parado = no se crea nada. Una descarga o refresco que termina DESPUÉS
        -- de Stop() llegaba aquí y dejaba un tag suelto que ya nadie borraba.
        if not NXHeadTags._running then
            self:remove(player)
            return
        end
        if (not CONFIG.SHOW_OWN_TAG) and player == LocalPlayer then
            self:remove(player)
            return
        end

        local tag = TagDatabase:Get(player.UserId)
        if not tag then
            self:remove(player)
            return
        end

        local character = player.Character
        if not character then
            return
        end
        local head = character:FindFirstChild("Head")
        if not head then
            return
        end

        local ctx = self.active[player]

        -- REUSE: same tag, just point the existing billboard at the new head.
        if ctx and tagSignature(ctx.tag) == tagSignature(tag) then
            ctx.billboard.Adornee = head
            if not ctx.billboard.Enabled then TagManager.entrada(ctx) end   -- reaparición
            ctx.billboard.Enabled = true
            ctx.adornee = head
            if ctx.username then
                ctx.textos.username = "@" .. player.Name
                ctx.username.Text = ctx.textos.username
            end
            return
        end

        -- REBUILD: brand new, or the tag changed after a refresh.
        if ctx then
            self:remove(player)
        end
        local newCtx = buildBillboard(player, tag)
        newCtx.adornee = head
        newCtx.billboard.Adornee = head
        local cont = self:_getContainer()
        -- Un solo tag por jugador: fuera los sueltos de una ejecución anterior.
        for _, viejo in ipairs(cont:GetChildren()) do
            if viejo.Name == newCtx.billboard.Name then viejo:Destroy() end
        end
        -- Si solo cambió el tag, se sustituye en el sitio sin repetir la entrada.
        if not ctx or ctx._marco then TagManager.entrada(newCtx) end
        newCtx.billboard.Parent  = cont
        self.active[player] = newCtx
    end

    function TagManager:refreshAll()
        for _, player in ipairs(Players:GetPlayers()) do
            self:apply(player)
        end
    end

    function TagManager:clearAll()
        for _, ctx in pairs(self.active) do
            TagManager.mostrarNombre(ctx)
            if ctx.billboard then
                ctx.billboard:Destroy()
            end
        end
        table.clear(self.active)
    end

    --==========================================================================
    -- PLAYER / CHARACTER WIRING
    --==========================================================================
    local connections = {}   -- [player] = { connection, ... }

    local function hookCharacter(player, character)
        task.spawn(function()
            local head = character:FindFirstChild("Head")
                or character:WaitForChild("Head", CONFIG.HEAD_WAIT_TIMEOUT)
            if head and player.Character == character then
                TagManager:apply(player)
            end
        end)
    end

    local function hookPlayer(player)
        connections[player] = connections[player] or {}

        if player.Character then
            hookCharacter(player, player.Character)
        end

        table.insert(connections[player], player.CharacterAdded:Connect(function(character)
            hookCharacter(player, character)
        end))

        -- On death/despawn: keep the billboard object (reuse), just hide it.
        table.insert(connections[player], player.CharacterRemoving:Connect(function()
            local ctx = TagManager.active[player]
            if ctx and ctx.billboard then
                ctx.billboard.Enabled = false
                ctx.billboard.Adornee = nil
                ctx.adornee = nil
            end
        end))
    end

    local function unhookPlayer(player)
        if connections[player] then
            for _, c in ipairs(connections[player]) do
                pcall(function() c:Disconnect() end)
            end
            connections[player] = nil
        end
        TagManager:remove(player)
    end

    --==========================================================================
    -- LOD TRANSITION  (animación pop al pasar de pill a círculo y viceversa)
    --==========================================================================
    -- Scramble: el rol y el usuario salen con letras al azar y se fijan de izquierda a
    -- derecha. Las cajas de texto tienen tamaño fijo: nada se mueve mientras tanto.
    local LETRAS = { role = "ABCEFHKLNPRSTXYZ0123456789", username = "abcdeghknopqrsuvxyz0123456789" }
    local function textoFinal(ctx)
        for clave, txt in pairs(ctx.textos) do
            if ctx[clave] then ctx[clave].Text = txt end
        end
    end
    local function scramble(ctx, gen)
        local filas = {}
        for clave, txt in pairs(ctx.textos) do
            if ctx[clave] then
                local letras = {}
                for ch in txt:gmatch("[%z\1-\127\194-\244][\128-\191]*") do letras[#letras + 1] = ch end
                filas[#filas + 1] = { lb = ctx[clave], letras = letras, azar = LETRAS[clave], retraso = clave == "role" and 0 or 0.08 }
            end
        end
        local DURA, t0 = 0.45, os.clock()
        local function pintar(t)
            for _, f in ipairs(filas) do
                local fijas = math.floor(math.clamp((t - f.retraso) / DURA, 0, 1) * #f.letras)
                local out = {}
                for i, ch in ipairs(f.letras) do
                    if i > fijas and ch ~= " " and ch ~= "@" then
                        local k = math.random(#f.azar)
                        ch = f.azar:sub(k, k)
                    end
                    out[i] = ch
                end
                f.lb.Text = table.concat(out)
            end
        end
        pintar(0)                                        -- nunca se llega a ver el texto real antes
        task.spawn(function()
            while true do
                task.wait(0.035)
                if ctx._lodGen ~= gen then return end    -- otra transición: ella pone el texto
                local t = os.clock() - t0
                if t >= DURA + 0.08 then break end
                pintar(t)
            end
            textoFinal(ctx)
        end)
    end

    local function setLOD(ctx, far)
        ctx.transitioning = true
        textoFinal(ctx)
        if not NXHeadTags._anim or (ctx.elapsed or 0) < 0.25 then
            if ctx._morph then ctx._morph.Visible = false end
            ctx._lodGen = (ctx._lodGen or 0) + 1
            if ctx._lodTw then for _, x in ipairs(ctx._lodTw) do x:Cancel() end end
            if far then
                ctx.circle.Visible = true
                ctx.circleScale.Scale = 1
                ctx.circle.BackgroundTransparency = CONFIG.CIRCLE_BG_TRANSPARENCY
                if ctx.circleGlow then ctx.circleGlow.Transparency = 0.15 end
                if ctx.circleIcon then
                    ctx.circleIcon.Rotation = 0
                    if ctx.circleIcon:IsA("ImageLabel") then ctx.circleIcon.ImageTransparency = 0 end
                end
                ctx.pillScale.Scale = 0
                if ctx.container then ctx.container.Visible = false end
            else
                ctx.container.Visible = true
                ctx.pillScale.Scale = 1
                ctx.pill.BackgroundTransparency = 0
                if ctx.stroke then ctx.stroke.Transparency = CONFIG.STROKE_T end
                for _, lb in ipairs({ ctx.role, ctx.username }) do
                    if lb then
                        lb.TextTransparency = 0
                        local st = lb:FindFirstChildOfClass("UIStroke")
                        if st then st.Transparency = (lb == ctx.role) and CONFIG.ROLE_STROKE_T or CONFIG.NAME_STROKE_T end
                    end
                end
                if ctx.icon and ctx.icon:IsA("ImageLabel") then ctx.icon.ImageTransparency = 0 end
                if ctx.iconWell then ctx.iconWell.BackgroundTransparency = CONFIG.WELL_T end
                for _, e in ipairs(ctx.extras) do e[1][e[2]] = e[3] end
                ctx.circle.BackgroundTransparency = 1
                if ctx.circleGlow then ctx.circleGlow.Transparency = 1 end
                ctx.circleScale.Scale = 0
                if ctx.circle then ctx.circle.Visible = false end
            end
            ctx.transitioning = false
            return
        end
        -- MORPH DE FORMA: solo cambia el CONTENEDOR. Una capa "morph" (mismo
        -- negro y borde) interpola tamaño y radio entre círculo y pill. El
        -- contenido de la pill NUNCA se escala ni se mueve: ya está en su sitio
        -- final y solo aparece/desaparece por opacidad.
        ctx._lodGen = (ctx._lodGen or 0) + 1
        local gen = ctx._lodGen
        if ctx._lodTw then for _, x in ipairs(ctx._lodTw) do x:Cancel() end end
        ctx._lodTw = {}
        local function tw(obj, info, props)
            local x = TweenService:Create(obj, info, props); x:Play()
            table.insert(ctx._lodTw, x); return x
        end
        local S = CONFIG.CIRCLE_SIZE
        local DURA  = 0.38
        local SHAPE = TweenInfo.new(DURA, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)   -- solo el contenedor
        local FADE  = TweenInfo.new(0.18, Enum.EasingStyle.Sine,  Enum.EasingDirection.Out)
        local SALE  = TweenInfo.new(0.1,  Enum.EasingStyle.Sine,  Enum.EasingDirection.Out)

        -- Capa morph (se crea una vez por tag).
        local m = ctx._morph
        if not m then
            m = Instance.new("Frame")
            m.Name = "Morph"; m.AnchorPoint = Vector2.new(0.5, 0.5)
            m.Position = UDim2.fromScale(0.5, 0.5)
            m.BackgroundColor3 = CONFIG.PILL_BG; m.BackgroundTransparency = 0
            m.BorderSizePixel = 0; m.Visible = false; m.ZIndex = 0
            local c = Instance.new("UICorner", m); c.Name = "C"
            local k = Instance.new("UIStroke", m)
            k.Name = "K"; k.Color = ctx.acento
            m.Parent = ctx._marco or ctx.billboard
            ctx._morph = m
        end
        local mc, mk = m:FindFirstChild("C"), m:FindFirstChild("K")
        local midSize, midRad = nil, nil
        if m.Visible then midSize, midRad = m.Size, mc.CornerRadius end

        -- Opacidad del contenido de la pill (texto + sus contornos + icono).
        local function contenido(alpha, info)
            local function set(o, prop, base)
                local v = base + (1 - base) * alpha
                if info then tw(o, info, { [prop] = v }) else o[prop] = v end
            end
            for _, lb in ipairs({ ctx.role, ctx.username }) do
                if lb then
                    set(lb, "TextTransparency", 0)
                    local st = lb:FindFirstChildOfClass("UIStroke")
                    if st then set(st, "Transparency", (lb == ctx.role) and CONFIG.ROLE_STROKE_T or CONFIG.NAME_STROKE_T) end
                end
            end
            if ctx.icon and ctx.icon:IsA("ImageLabel") then set(ctx.icon, "ImageTransparency", 0) end
            if ctx.iconWell then set(ctx.iconWell, "BackgroundTransparency", CONFIG.WELL_T) end
            for _, e in ipairs(ctx.extras) do set(e[1], e[2], e[3]) end
        end
        local function pillFondo(on)
            ctx.pill.BackgroundTransparency = on and 0 or 1
            if ctx.stroke then ctx.stroke.Transparency = on and CONFIG.STROKE_T or 1 end
        end
        local function circuloOn(on)
            ctx.circle.Visible = on
            ctx.circleScale.Scale = 1
            ctx.circle.BackgroundTransparency = on and CONFIG.CIRCLE_BG_TRANSPARENCY or 1
            if ctx.circleGlow then ctx.circleGlow.Transparency = on and 0.15 or 1 end
            if ctx.circleIcon then
                ctx.circleIcon.Rotation = 0
                if ctx.circleIcon:IsA("ImageLabel") then ctx.circleIcon.ImageTransparency = on and 0 or 1 end
            end
        end
        local function fin()
            if ctx._lodGen ~= gen then return end
            m.Visible = false
            ctx.transitioning = false
        end

        ctx.container.Visible = true
        local pillSize = ctx.pill.Size                   -- medida fija de la tarjeta (en píxeles)
        local circSize = UDim2.fromOffset(S, S)

        -- El logo entra y sale por opacidad, con un ajuste de tamaño mínimo.
        local logo = ctx.circleIcon
        local function soloLogo(desde)                   -- círculo sin fondo: lo pone la capa morph
            ctx.circle.Visible = true
            ctx.circle.BackgroundTransparency = 1
            if ctx.circleGlow then ctx.circleGlow.Transparency = 1 end
            if logo then logo.ImageTransparency = desde end
        end
        local function forma(tam, radio, borde, transp, info)
            local r = UDim.new(0, radio)
            if info then
                tw(m, info, { Size = tam })
                tw(mc, info, { CornerRadius = r })
                tw(mk, info, { Thickness = borde, Transparency = transp })
            else
                m.Size, mc.CornerRadius = midSize or tam, midRad or r
                if not midSize then mk.Thickness, mk.Transparency = borde, transp end
                m.Visible = true
            end
        end

        ctx.pillScale.Scale = 1
        pillFondo(false)
        if far then
            -- tarjeta -> círculo: el contenido se desvanece mientras la forma se recoge,
            -- y el logo aparece cuando ya casi es un círculo.
            circuloOn(false)
            forma(pillSize, CONFIG.PILL_RADIUS, 1.3, CONFIG.STROKE_T)
            contenido(1, SALE)
            forma(circSize, S / 2, 1.6, 0.15, SHAPE)
            task.delay(0.14, function()
                if ctx._lodGen ~= gen then return end
                soloLogo(1)
                ctx.circleScale.Scale = 0.86
                tw(ctx.circleScale, SHAPE, { Scale = 1 })
                if logo then tw(logo, FADE, { ImageTransparency = 0 }) end
            end)
            task.delay(DURA + 0.14, function()
                if ctx._lodGen ~= gen then return end
                ctx.pillScale.Scale = 0
                circuloOn(true)
                fin()
            end)
        else
            -- círculo -> tarjeta: el logo se va, la forma se abre y el contenido entra
            -- con los textos descifrándose.
            soloLogo(logo and logo.ImageTransparency or 1)
            if logo then tw(logo, SALE, { ImageTransparency = 1 }) end
            tw(ctx.circleScale, SALE, { Scale = 0.86 })
            contenido(1)
            forma(circSize, S / 2, 1.6, 0.15)
            forma(pillSize, CONFIG.PILL_RADIUS, 1.3, CONFIG.STROKE_T, SHAPE)
            task.delay(0.15, function()
                if ctx._lodGen ~= gen then return end
                circuloOn(false)
                contenido(0, FADE)
                scramble(ctx, gen)
            end)
            task.delay(DURA, function()
                if ctx._lodGen ~= gen then return end
                contenido(0)
                pillFondo(true)
                fin()
            end)
        end
    end

    --==========================================================================
    -- MASTER ANIMATION LOOP  (one connection drives every tag)
    --==========================================================================
    local renderConn
    local tagFrameSkip = 0
    local function startLoop()
        if renderConn then return end
        local acumulado = 0
        renderConn = RunService.RenderStepped:Connect(function(dt)
            -- 10 revisiones por segundo: aquí solo se mira la distancia y si la cabeza
            -- sigue ahí; las transiciones van por tween. Si se reactivan GLOW_ALL o
            -- CIRCLE_GLOW_BREATHE hay que volver a cada frame.
            acumulado = acumulado + dt
            if acumulado < 0.1 then return end
            dt, acumulado = acumulado / 3, 0         -- /3 conserva la velocidad percibida
            local cam = workspace.CurrentCamera
            local camPos = cam and cam.CFrame.Position
            for _, ctx in pairs(TagManager.active) do
                TagManager.ocultarNombre(ctx)
                if not ctx.adornee or not ctx.adornee.Parent then
                    -- El adornee se fue: muerte, respawn o STREAMING al alejarte.
                    -- Antes nos quedábamos con el tag APAGADO hasta el próximo
                    -- refresh del JSON (hasta 5 min) => por eso "tardaba en volver".
                    -- Ahora reintentamos enganchar la cabeza viva ~4 veces/seg, así
                    -- al regresar (o al re-streamear la cabeza) el tag reaparece YA.
                    ctx._reacquireAt = ctx._reacquireAt or 0
                    if os.clock() >= ctx._reacquireAt then
                        ctx._reacquireAt = os.clock() + 0.25
                        local char = ctx.player and ctx.player.Character
                        local head = char and char:FindFirstChild("Head")
                        if head then
                            ctx.adornee           = head
                            ctx.billboard.Adornee = head
                            if not ctx.billboard.Enabled then TagManager.entrada(ctx) end
                            ctx.billboard.Enabled = true
                        else
                            ctx.billboard.Enabled = false   -- aún sin cabeza: self-heal
                        end
                    end
                elseif ctx.billboard.Enabled then
                    ctx.elapsed += dt

                    -- LOD: lejos => círculo; cerca => pill (con histéresis para no parpadear).
                    if camPos and ctx.circle and ctx.container then
                        local dist = (camPos - ctx.adornee.Position).Magnitude
                        local far = ctx.isFar
                        if ctx.isFar and dist < (CONFIG.CIRCLE_DISTANCE - 8) then
                            far = false
                        elseif (not ctx.isFar) and dist > (CONFIG.CIRCLE_DISTANCE + 8) then
                            far = true
                        end
                        if far ~= ctx.isFar then
                            ctx.isFar = far
                            setLOD(ctx, far)
                        end
                    end

                    if ctx._squashAt and ctx.circle then
                        local st = os.clock() - ctx._squashAt
                        local S = CONFIG.CIRCLE_SIZE
                        if st >= 0.55 or ctx._lodGen and not ctx.isFar then
                            ctx._squashAt = nil
                            ctx.circle.Size = UDim2.fromOffset(S, S)
                        else
                            -- muelle crítico-bajo: 1er golpe marcado (~16%), 2º rebote corto, asienta firme
                            local d = 0.14 * math.exp(-7 * st) * math.sin(st * 16 + 0.9)
                            ctx.circle.Size = UDim2.fromOffset(S * (1 + d), S * (1 - d * 0.85))
                        end
                    end

                    -- GLOW para todos: halo que late (independiente de la animación del rol).
                    -- Se pausa durante la transición de LOD para no pelear con el fade.
                    if CONFIG.GLOW_ALL and not ctx.transitioning and NXHeadTags._anim then
                        local g = 0.5 + 0.5 * math.sin(ctx.elapsed * 2.5)
                        if ctx.glow then
                            ctx.glow.Transparency = lerp(0.30, 0.72, g)
                            ctx.glow.Thickness    = lerp(3.5, 7, g)
                        end
                    end

                    if ctx.isFar and not ctx.transitioning and NXHeadTags._anim then
                        local t = ctx.elapsed
                        if CONFIG.CIRCLE_GLOW_BREATHE and ctx.circleGlow then
                            local breath = 0.5 + 0.5 * math.sin(t * 1.8)
                            ctx.circleGlow.Transparency = lerp(0.12, 0.45, breath)
                            ctx.circleGlow.Thickness    = lerp(2.8, 4.8, breath)
                        end
                        if CONFIG.CIRCLE_LOGO_PULSE and ctx.circleScale then
                            local pulse = 0.5 + 0.5 * math.sin(t * 2.2)
                            ctx.circleScale.Scale = lerp(0.95, 1.05, pulse)
                        end
                    end

                    -- Animación premium por-rol (solo cuando se ve la pill, no el círculo).
                    -- Formato horizontal ESTÁTICO: sin animaciones internas (nada
                    -- de escala/posición/color sobre el texto). Bloque desactivado.
                    if false and (not ctx.isFar) and ctx.anim and ctx.anim.update and NXHeadTags._anim then
                        pcall(ctx.anim.update, ctx, ctx.elapsed)
                        -- Borde secundario: conserva el pulso de la animación
                        -- pero a ~40% de grosor y más translúcido (no compite).
                        local sk = ctx.stroke
                        if sk then
                            sk.Thickness    = 0.9 + (sk.Thickness - 1) * 0.35
                            sk.Transparency = 0.45 + math.clamp(sk.Transparency, 0, 1) * 0.5
                        end
                        -- Fondo negro puro fijo: las animaciones no lo aclaran.
                        if ctx.pill and not ctx.transitioning then
                            ctx.pill.BackgroundColor3 = CONFIG.PILL_BG
                            ctx.pill.BackgroundTransparency = 0
                        end
                    end
                end
            end
        end)
    end

    --==========================================================================
    -- DATABASE REFRESH LOOP  (download once, retry on failure, refresh on timer)
    --==========================================================================
    local function startRefreshLoop()
        -- Turno: al apagar y encender los tags, el bucle anterior se retira solo.
        NXHeadTags._turno = (NXHeadTags._turno or 0) + 1
        local turno = NXHeadTags._turno
        task.spawn(function()
            while NXHeadTags._running and NXHeadTags._turno == turno do
                if not TagDatabase._loaded then
                    TagDatabase:Load(false)
                    TagManager:refreshAll()
                    task.wait(CONFIG.RETRY_INTERVAL)
                elseif CONFIG.REFRESH_INTERVAL > 0 then
                    task.wait(CONFIG.REFRESH_INTERVAL)
                    if NXHeadTags._running and NXHeadTags._turno == turno then
                        TagDatabase:Load(true)
                        TagManager:refreshAll()
                    end
                else
                    task.wait(5)
                end
            end
        end)
    end

    --==========================================================================
    -- PUBLIC API
    --==========================================================================
    function NXHeadTags.Start()
        if NXHeadTags._running then return end
        NXHeadTags._running = true

        -- Immediate load for snappiness (the refresh loop also retries/refreshes).
        task.spawn(function()
            if TagDatabase:Load(false) then
                TagManager:refreshAll()
            end
        end)

        if _G.NXV2 and _G.NXV2.onReady then
            _G.NXV2.onReady(function()
                TagManager:refreshAll()
            end)
        end

        for _, player in ipairs(Players:GetPlayers()) do
            hookPlayer(player)
        end
        NXHeadTags._playerAdded    = Players.PlayerAdded:Connect(hookPlayer)
        NXHeadTags._playerRemoving = Players.PlayerRemoving:Connect(unhookPlayer)

        startLoop()
        startRefreshLoop()
    end

    function NXHeadTags.Stop()
        NXHeadTags._running = false
        if NXHeadTags._playerAdded then NXHeadTags._playerAdded:Disconnect() end
        if NXHeadTags._playerRemoving then NXHeadTags._playerRemoving:Disconnect() end
        NXHeadTags._playerAdded, NXHeadTags._playerRemoving = nil, nil

        if renderConn then renderConn:Disconnect(); renderConn = nil end

        for player in pairs(connections) do
            unhookPlayer(player)
        end
        TagManager:clearAll()
        -- La carpeta se va entera, con cualquier tag suelto que quedara dentro.
        _G.NXCapa.limpiar("NXHeadTags")
        TagManager.container = nil
    end

    function NXHeadTags.Redraw()
        pcall(function() TagManager:refreshAll() end)
    end

    function NXHeadTags.Refresh()
        task.spawn(function()
            if TagDatabase:Load(true) then
                TagManager:refreshAll()
            end
        end)
    end

    function NXHeadTags.SetEnabled(on)
        if on then NXHeadTags.Start() else NXHeadTags.Stop() end
    end

    -- Activa/desactiva el TP al tocar un tag sin parar el resto del sistema.
    function NXHeadTags.SetTeleportEnabled(on)
        CONFIG.TP_ON_CLICK = on and true or false
    end
    function NXHeadTags.IsTeleportEnabled() return CONFIG.TP_ON_CLICK end

    -- Muestra/oculta SOLO el tag de TU propio personaje, sin tocar a los demás
    -- (los tags del resto siguen igual). Lo usa el botón de la barra superior.
    function NXHeadTags.SetShowOwnTag(on)
        CONFIG.SHOW_OWN_TAG = on and true or false
        pcall(function() TagManager:apply(LocalPlayer) end)
    end

    -- Activa/desactiva el glow + shimmer de los tags (lo usa el toggle de
    -- Animaciones del Analyzer). El LOD (pill<->círculo) sigue funcionando.
    function NXHeadTags.SetAnimationsEnabled(on)
        NXHeadTags._anim = on and true or false
    end

    -- Add/override a tag locally without editing GitHub (great for testing).
    function NXHeadTags.SetLocalOverride(userId, data)
        TagDatabase._resolved[tostring(userId)] = TagDatabase:_resolveEntry(data or {})
        local p = Players:GetPlayerByUserId(tonumber(userId))
        if p then
            TagManager:apply(p)
        end
    end

    --==========================================================================
    -- GO
    --==========================================================================
    _G.NXHeadTags = NXHeadTags
    NXHeadTags.Start()
end


-- Aplica la preferencia guardada del toggle (Fase 1). Seguro aunque el
-- módulo no exista: si _G.NXHeadTags es nil, no hace nada.
if _G.NXHeadTags and not store.headTags then
	_G.NXHeadTags.SetEnabled(false)
end

-- Aplica la preferencia guardada de "mi tag" (botón de la barra superior): si lo
-- dejaste oculto, se quita SOLO tu propio tag al cargar (sin afectar a los demás).
if _G.NXHeadTags and _G.NXHeadTags.SetShowOwnTag and store.ownTag == false then
	_G.NXHeadTags.SetShowOwnTag(false)
end

-- Aplica la preferencia guardada de Animaciones: si las dejaste apagadas,
-- también se calma el glow/shimmer de los head tags al cargar.
if _G.NXHeadTags and _G.NXHeadTags.SetAnimationsEnabled and store.animations == false then
	_G.NXHeadTags.SetAnimationsEnabled(false)
end

-- ╔══════════════════════════════════════════════════════════════════════╗
-- ║   PRISM LOOK · capa visual premium (glass + borde neón + ripple)     ║
-- ╠══════════════════════════════════════════════════════════════════════╣
-- ║  Capa ADITIVA. No toca tu arquitectura: reusa tus hooks de tema       ║
-- ║  (themed/onRepaint/C => todo sale de C.accent y cambia EN VIVO con    ║
-- ║  el tema), tu motionTween (respeta el toggle de Animaciones de        ║
-- ║  Ajustes) y track() para autolimpiarse al cerrar. Va en una IIFE:     ║
-- ║  no añade NI UNA variable a tu scope de archivo (registros aislados).  ║
-- ║  Apaga lo que no quieras en la tabla PRISM de abajo.                  ║
-- ╚══════════════════════════════════════════════════════════════════════╝
-- (IIFE: scope de registros propio, no suma locales a tu chunk principal)
;(function()
	local _S = _G.NXServices or {}
	local RunService = _S.RunService or game:GetService("RunService")
	local Lighting   = game:GetService("Lighting")

	-- ▼▼▼ AJUSTA AQUÍ (true/false para encender/apagar cada efecto) ▼▼▼
	-- Solo se ven con un tema de brillo: aplicarBrillo() los enciende o apaga al
	-- cargar y en cada cambio de tema.
	local isGlow = C._glow
	local PRISM = {
		neonBorder   = true,
		titleShimmer = true,
		headerLine   = true,
		glassBlur    = false,
		popOpen      = true,
		ripple       = true,
		blurSize     = 0,
		spinSpeed    = 30,
	}
	-- ▲▲▲ ───────────────────────────────────────────────────────── ▲▲▲

	-- Mezclas de color: el neón se DERIVA de C.accent (respeta el tema).
	local lerp    = _G.NXDS.lerp
	local lighten = _G.NXDS.lighten
	local darken  = _G.NXDS.darken

	local function neonSeq()
		local a = C.accent
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0.00, darken(a, 0.60)),
			ColorSequenceKeypoint.new(0.15, darken(a, 0.40)),
			ColorSequenceKeypoint.new(0.30, lighten(a, 0.70)),
			ColorSequenceKeypoint.new(0.45, darken(a, 0.40)),
			ColorSequenceKeypoint.new(1.00, darken(a, 0.60)),
		})
	end
	local function titleSeq()
		local a = C.accent
		return ColorSequence.new({
			ColorSequenceKeypoint.new(0.0, lighten(a, 0.05)),
			ColorSequenceKeypoint.new(0.5, lighten(a, 0.85)),
			ColorSequenceKeypoint.new(1.0, lighten(a, 0.05)),
		})
	end

	-- 1) BORDE NEÓN ANIMADO (sobre el UIStroke de la ventana 'main')
	local neonGrad
	if PRISM.neonBorder then
		pcall(function()
			local winStroke = main:FindFirstChildOfClass("UIStroke")
			if winStroke then
				neonGrad = Instance.new("UIGradient", winStroke)
				neonGrad.Color = neonSeq()
			end
		end)
	end

	-- 2) SHIMMER EN EL TÍTULO
	local titleGrad
	if PRISM.titleShimmer then
		pcall(function()
			titleGrad = Instance.new("UIGradient", title)
			titleGrad.Color = titleSeq()
		end)
	end

	-- 3) LÍNEA DE ACENTO BAJO LA CABECERA (se atenúa en los bordes)
	local line
	if PRISM.headerLine then
		pcall(function()
			line = Instance.new("Frame", header)
			line.Size = UDim2.new(1, 0, 0, 1)
			line.Position = UDim2.new(0, 0, 1, -1)
			line.BorderSizePixel = 0
			line.BackgroundColor3 = C.accent
			line.BackgroundTransparency = 0.5
			line.ZIndex = 2
			themed(line, "BackgroundColor3", "accent")
			local g = Instance.new("UIGradient", line)
			g.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(1, 1),
			})
		end)
	end

	-- 4) EFECTO CRISTAL: desenfoque del fondo 3D al abrir el panel.
	-- Quita cualquier blur previo para que al recargar el script no se acumulen.
	for _, v in ipairs(Lighting:GetChildren()) do
		if v.Name == "PrismGlass" then v:Destroy() end
	end
	local blur
	if PRISM.glassBlur then
		blur = Instance.new("BlurEffect")
		blur.Name = "PrismGlass"
		blur.Size = 0
		blur.Parent = Lighting
		track(gui.Destroying:Connect(function()
			if blur then blur:Destroy() end
		end))
	end

	-- 5) APERTURA con POP (UIScale sobre 'main': es visual, NO afecta drag/resize)
	local mainScale
	if PRISM.popOpen then
		mainScale = Instance.new("UIScale", main)
		mainScale.Scale = 1
	end

	local OPEN_INFO  = TweenInfo.new(0.34, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local FADE_INFO  = TweenInfo.new(0.30, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local CLOSE_INFO = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

	local function playOpen()
		if mainScale and isGlow then
			mainScale.Scale = 0.9
			motionTween(mainScale, OPEN_INFO, { Scale = 1 })
		end
		if blur then motionTween(blur, FADE_INFO, { Size = PRISM.blurSize }) end
	end
	local function playClose()
		if blur then motionTween(blur, CLOSE_INFO, { Size = 0 }) end
	end

	-- Tu setHidden ya alterna gui.Enabled (botón "–" y tecla RightShift):
	-- escuchamos ese cambio para disparar pop+blur sin tocar tu función.
	track(gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if gui.Enabled then playOpen() else playClose() end
	end))
	if gui.Enabled then task.defer(playOpen) end   -- también al cargar el script

	-- 6) RIPPLE (onda al pulsar) en los botones, presente y futuros.
	local Mouse = player:GetMouse()
	local function attachRipple(btn)
		local sx = btn.Size.X
		if sx.Scale <= 0 and sx.Offset < 50 then return end   -- salta los semáforos/iconos
		if btn:GetAttribute("PrismRipple") then return end
		-- Tabs excluidas: ClipsDescendants recorta en rectángulo (ignora UICorner) y la
		-- onda blanca se veía como un cuadro semi-blanco al pulsar. Antes se salvaban
		-- por tener Offset 0 (AutomaticSize); con ancho fijo (fitTabs) ya no.
		if btn:IsDescendantOf(tabBar) then return end
		btn:SetAttribute("PrismRipple", true)
		btn.ClipsDescendants = true
		track(btn.MouseButton1Down:Connect(function()
			if not isGlow or not ANIM.enabled then return end
			local circle = Instance.new("Frame")
			circle.AnchorPoint = Vector2.new(0.5, 0.5)
			circle.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			circle.BackgroundTransparency = 0.78
			circle.BorderSizePixel = 0
			circle.Position = UDim2.fromOffset(Mouse.X - btn.AbsolutePosition.X,
				Mouse.Y - btn.AbsolutePosition.Y)
			circle.Size = UDim2.fromOffset(0, 0)
			circle.ZIndex = btn.ZIndex + 5
			Instance.new("UICorner", circle).CornerRadius = UDim.new(1, 0)
			circle.Parent = btn
			local d = math.max(btn.AbsoluteSize.X, btn.AbsoluteSize.Y) * 2
			motionTween(circle,
				TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = UDim2.fromOffset(d, d), BackgroundTransparency = 1 })
			task.delay(0.5, function() if circle then circle:Destroy() end end)
		end))
	end
	if PRISM.ripple then                                  -- los que ya existen: aplicarBrillo()
		track(main.DescendantAdded:Connect(function(d)
			if isGlow and d:IsA("TextButton") then task.defer(function() pcall(attachRipple, d) end) end
		end))
	end

	-- 7) LATIDO: gira el borde neón y mueve el shimmer. Respeta animaciones
	-- (se calma si las apagas) y solo trabaja cuando el panel está visible.
	local shim = 0
	local strokeGrads = {}
	track(RunService.Heartbeat:Connect(function(dt)
		if not isGlow or not gui.Enabled or not ANIM.enabled then return end
		if neonGrad then neonGrad.Rotation = (neonGrad.Rotation + dt * PRISM.spinSpeed) % 360 end
		if titleGrad then
			shim = (shim + dt * 0.25) % 2
			titleGrad.Offset = Vector2.new(shim - 1, 0)
		end
		for i = #strokeGrads, 1, -1 do
			local g = strokeGrads[i]
			if g.Parent then
				g.Rotation = (g.Rotation + dt * 20) % 360
			else
				table.remove(strokeGrads, i)
			end
		end
	end))

	-- 8) Encender o apagar todo lo anterior según el TEMA EN VIVO.
	local antes = false
	local function aplicarBrillo()
		isGlow = C._glow
		if neonGrad  then neonGrad.Enabled  = isGlow; neonGrad.Color  = neonSeq()  end
		if titleGrad then titleGrad.Enabled = isGlow; titleGrad.Color = titleSeq() end
		if line then line.Visible = isGlow end
		if isGlow == antes then return end
		antes = isGlow
		table.clear(strokeGrads)
		if not isGlow then return end
		-- Bordes que giran y botones con onda: una sola pasada, no en cada fotograma.
		-- Las tarjetas de perfil se recrean en cada análisis y no giran.
		for _, d in ipairs(main:GetDescendants()) do
			if d:IsA("TextButton") then
				if PRISM.ripple then pcall(attachRipple, d) end
			elseif d:IsA("UIGradient") and d.Name ~= "NXBisel" and d.Parent:IsA("UIStroke")
				and not (d:IsDescendantOf(profilePage) or d:IsDescendantOf(statsPage)
					or d:IsDescendantOf(itemsPage) or d:IsDescendantOf(analysisPage)) then
				table.insert(strokeGrads, d)
			end
		end
	end
	aplicarBrillo()
	onRepaint(aplicarBrillo)
end)()

-- ╔══════════════════════════════════════════════════════════════════════╗
-- ║   PRISM HUD + NX  ·  barra superior · logo NX · TP-al-tocar-el-tag   ║
-- ╠══════════════════════════════════════════════════════════════════════╣
-- ║  · Barra HUD arriba (score · ms · fps) que se ADAPTA al tema (C).     ║
-- ║  · Logo NX en la cabecera del panel (tu marca siempre presente).      ║
-- ║  · Círculo del tag re-estilizado a "badge sólido" como tu imagen.     ║
-- ║  · TP robusto al tocar el tag: proyecta cada jugador-con-tag a la     ║
-- ║    pantalla y TP al más cercano al cursor (basta click cerca de él).  ║
-- ║  IIFE: registros aislados. Usa themed/track/C => cambia con el tema.   ║
-- ╚══════════════════════════════════════════════════════════════════════╝
;(function()
	local _S = _G.NXServices or {}
	local RunService = _S.RunService or game:GetService("RunService")
	local UIS        = _S.UserInputService or game:GetService("UserInputService")
	local Players    = _S.Players or game:GetService("Players")

	-- ── 0) TOOLTIP minimalista: etiqueta flotante al pasar el cursor sobre
	-- los iconos del HUD (resuelve el "no se sabe qué hace cada icono"). Una
	-- sola etiqueta reutilizada; se autolimpia con track() al cerrar la GUI.
	local tip
	local function attachTip(obj, text)
		track(obj.MouseEnter:Connect(function()
			if not tip then
				tip = Instance.new("TextLabel")
				tip.Name = "PrismTip"
				tip.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
				tip.BackgroundTransparency = 0.05
				tip.TextColor3 = Color3.fromRGB(240, 240, 240)
				tip.Font = Enum.Font.GothamMedium
				tip.TextSize = 12
				tip.AutomaticSize = Enum.AutomaticSize.XY
				tip.ZIndex = 60
				tip.Parent = gui
				local tcz = Instance.new("UICorner", tip); tcz.CornerRadius = UDim.new(0, 6)
				local tpz = Instance.new("UIPadding", tip)
				tpz.PaddingLeft = UDim.new(0, 8); tpz.PaddingRight = UDim.new(0, 8)
				tpz.PaddingTop = UDim.new(0, 3); tpz.PaddingBottom = UDim.new(0, 3)
				local tsz = Instance.new("UIStroke", tip); tsz.Color = C.accent; tsz.Transparency = 0.3
				themed(tsz, "Color", "accent")
			end
			tip.Text = text
			tip.Visible = true
			tip.AnchorPoint = Vector2.new(0.5, 0)              -- centrado bajo el icono
			local ap = obj.AbsolutePosition
			local cam = workspace.CurrentCamera
			local vpX = (cam and cam.ViewportSize.X) or 1280
			local cx = math.clamp(ap.X + obj.AbsoluteSize.X / 2, 70, vpX - 70)   -- no se sale por los lados
			-- SIEMPRE debajo del icono (si saliera arriba, se cortaría y no se vería)
			tip.Position = UDim2.fromOffset(cx, ap.Y + obj.AbsoluteSize.Y + 6)
		end))
		track(obj.MouseLeave:Connect(function()
			if tip then tip.Visible = false end
		end))
	end

	-- ── 1) LOGO NX de la esquina: RETIRADO (v3.8.1) ─────────────────────────
	-- El usuario pidió quitar el logo de la esquina y reaprovechar el espacio.
	-- Sin el badge, los controles de ventana pasan a la esquina derecha del
	-- todo (ver abajo) y el título recupera el ancho que ocupaba el logo.



	-- ── 2) BARRA HUD arriba-DERECHA (jugadores · ms · fps + Discord) ─────
	-- Iconos vectoriales (dibujados con Frames). Sin emojis.
	-- Invite rota en fragmentos (anti-grep casual).
	local DISCORD_INVITE  = ("https://" .. "disc" .. "ord.gg/" .. "JgsW2" .. "M6322")
	local DISCORD_LOGO_ID = (_G.NXIcons and _G.NXIcons.discord) or ""
	local pingLabel, fpsLabel, playersLabel
	pcall(function()
		local hud = Instance.new("Frame")
		hud.Name = "PrismHUD"
		hud.AnchorPoint = Vector2.new(1, 0)
		hud.Position = UDim2.new(1, -12, 0, 10)            -- esquina superior DERECHA
		hud.Size = UDim2.fromOffset(60, 46)
		hud.AutomaticSize = Enum.AutomaticSize.X
		hud.BackgroundColor3 = C.bg                          -- fondo SINCRONIZADO con el tema (cambia al cambiar la UI)
		themed(hud, "BackgroundColor3", "bg")
		hud.BorderSizePixel = 0
		_G.NXEntrada.esconder(3, -12, hud)
		hud.Parent = gui
		local hc = Instance.new("UICorner", hud); hc.CornerRadius = UDim.new(0, 12)
		local hs = Instance.new("UIStroke", hud)
		hs.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		-- Mismo borde que la ventana. Sin Color el trazo era negro y tapaba el degradado.
		local relieve = Instance.new("UIGradient", hud)
		relieve.Rotation = 90
		local function pintarMarco()
			local glow = _G.NXTheme and _G.NXTheme.isGlow and _G.NXTheme.isGlow()
			-- Relieve: más clara arriba y más oscura abajo.
			hud.BackgroundTransparency = _G.NXDS.VIDRIO.barra
			hud.BackgroundColor3 = _G.NXDS.lighten(C.bg, 0.08)
			local clara = (C.bg.R + C.bg.G + C.bg.B) / 3 > 0.5
			relieve.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(1, 1, 1):Lerp(Color3.new(1, 1, 1), clara and 0.86 or 0.5))
			hs.Color        = glow and C.accent or C.border
			hs.Transparency = glow and 0.15 or 0.5
			hs.Thickness    = glow and 1.8 or 1
		end
		pintarMarco()
		onRepaint(pintarMarco)
		local hudGlowGrad = Instance.new("UIGradient", hs)
		hudGlowGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0.00, Color3.fromRGB(180, 180, 190)),
			ColorSequenceKeypoint.new(0.15, Color3.fromRGB(220, 220, 230)),
			ColorSequenceKeypoint.new(0.30, Color3.fromRGB(255, 255, 255)),
			ColorSequenceKeypoint.new(0.45, Color3.fromRGB(220, 220, 230)),
			ColorSequenceKeypoint.new(1.00, Color3.fromRGB(180, 180, 190)),
		})
		track(RunService.Heartbeat:Connect(function(dt)
		if not gui.Enabled or not ANIM.enabled then return end
		if hudGlowGrad and hud.Parent then
			hudGlowGrad.Rotation = (hudGlowGrad.Rotation + dt * 20) % 360
		end
	end))

		local lay = Instance.new("UIListLayout", hud)
		lay.FillDirection = Enum.FillDirection.Horizontal
		lay.VerticalAlignment = Enum.VerticalAlignment.Center
		lay.Padding = UDim.new(0, 10)
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		local hp = Instance.new("UIPadding", hud)
		hp.PaddingLeft = UDim.new(0, 12); hp.PaddingRight = UDim.new(0, 12)
		hp.PaddingTop = UDim.new(0, 5); hp.PaddingBottom = UDim.new(0, 5)

		-- Ancho de la cifra más larga posible + su unidad (14 px y 11 px, como en poner()).
		local function medir(cifra, unidad)
			local TS = game:GetService("TextService")
			local lim = Vector2.new(1000, 100)
			local ok, w = pcall(function()
				return TS:GetTextSize(cifra, 14, Enum.Font.GothamBold, lim).X
					+ TS:GetTextSize(unidad, 11, Enum.Font.GothamBold, lim).X
			end)
			return math.ceil(ok and w or (#cifra * 10 + #unidad * 8)) + 4
		end
		local maxJug = tostring(math.max(Players.MaxPlayers or 0, 10))
		local order = 0
		-- celda = icono (emoji O dibujo vectorial vía drawFn) + valor
		local function cell(emoji, text, valueColor, drawFn, minW)
			order += 1
			local holder = Instance.new("Frame", hud)
			holder.BackgroundTransparency = 1
			holder.AutomaticSize = Enum.AutomaticSize.X
			holder.Size = UDim2.fromOffset(0, 28)
			holder.LayoutOrder = order
			local hl = Instance.new("UIListLayout", holder)
			hl.FillDirection = Enum.FillDirection.Horizontal
			hl.VerticalAlignment = Enum.VerticalAlignment.Center
			hl.Padding = UDim.new(0, 6)
			local ic = Instance.new("TextLabel", holder)
			ic.BackgroundTransparency = 1
			ic.AutomaticSize = Enum.AutomaticSize.X
			ic.Size = UDim2.fromOffset(0, 28)
			ic.Font = Enum.Font.GothamBold
			ic.TextSize = 15
			ic.TextColor3 = C.subtext
			ic.LayoutOrder = 1
			themed(ic, "TextColor3", "subtext")
			if drawFn then
				ic.Text = ""
				ic.AutomaticSize = Enum.AutomaticSize.None
				ic.Size = UDim2.fromOffset(22, 22)
				pcall(drawFn, ic)
			elseif not emoji then
				ic:Destroy()                     -- sin icono (p.ej. FPS)
			else
				ic.Text = emoji
				ic.AutomaticSize = Enum.AutomaticSize.None
				ic.Size = UDim2.fromOffset(20, 20)
			end
			local v = Instance.new("TextLabel", holder)
			v.BackgroundTransparency = 1
			v.AutomaticSize = Enum.AutomaticSize.X
			v.Size = UDim2.fromOffset(0, 28)
			v.Font = Enum.Font.GothamBold
			v.Text = text
			v.TextSize = 14
			v.TextXAlignment = Enum.TextXAlignment.Left
			v.TextColor3 = valueColor or C.text
			v.LayoutOrder = 2
			v.RichText = true
			if minW then                                 -- ancho FIJO: la barra nunca cambia de tamaño
				v.AutomaticSize = Enum.AutomaticSize.None
				v.Size = UDim2.fromOffset(minW, 28)
			end
			return v
		end
		-- Cifra destacada + unidad atenuada. nivel: nil (normal), "warn" o "bad".
		local lecturas = {}
		local function poner(lbl, valor, unidad, nivel)
			if not lbl then return end
			lecturas[lbl] = { valor, unidad, nivel }
			lbl.TextColor3 = C[nivel or "text"]
			lbl.Text = ('%s<font size="11" color="#%s">%s</font>'):format(valor, C.subtext:ToHex(), unidad)
		end
		local function divider()
			order += 1
			local d = Instance.new("Frame", hud)
			d.Size = UDim2.fromOffset(1, 16)
			d.BackgroundColor3 = C.border
			themed(d, "BackgroundColor3", "border")
			d.BackgroundTransparency = 0.35
			d.BorderSizePixel = 0
			d.LayoutOrder = order
		end

		-- ICONO FPS dibujado: 3 barritas tipo gráfico (acento, temable).
		local function drawBars(parent)
			local alturas = { 8, 12, 16 }
			for i = 1, 3 do
				local bar = Instance.new("Frame", parent)
				bar.AnchorPoint = Vector2.new(0, 1)
				bar.Position = UDim2.new(0, (i - 1) * 6 + 2, 1, -2)
				bar.Size = UDim2.fromOffset(4, alturas[i])
				bar.BorderSizePixel = 0
				bar.BackgroundColor3 = C.accent
				themed(bar, "BackgroundColor3", "accent")
				Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 1)
			end
		end
		-- ICONO DISCORD dibujado: burbuja de chat blanca con 3 puntitos blurple.
		local function drawBubble(parent)
			local body = Instance.new("Frame", parent)
			body.AnchorPoint = Vector2.new(0.5, 0.5)
			body.Position = UDim2.new(0.5, 0, 0.42, 0)
			body.Size = UDim2.fromScale(0.78, 0.56)
			body.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			body.BorderSizePixel = 0
			Instance.new("UICorner", body).CornerRadius = UDim.new(0.42, 0)
			local tail = Instance.new("Frame", parent)
			tail.AnchorPoint = Vector2.new(0.5, 0.5)
			tail.Position = UDim2.new(0.38, 0, 0.7, 0)
			tail.Size = UDim2.fromScale(0.18, 0.18)
			tail.Rotation = 45
			tail.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			tail.BorderSizePixel = 0
			for i = 1, 3 do
				local dot = Instance.new("Frame", body)
				dot.AnchorPoint = Vector2.new(0.5, 0.5)
				dot.Position = UDim2.new(0.27 + (i - 1) * 0.23, 0, 0.5, 0)
				dot.Size = UDim2.fromScale(0.14, 0.2)
				dot.BackgroundColor3 = Color3.fromRGB(88, 101, 242)
				dot.BorderSizePixel = 0
				Instance.new("UICorner", dot).CornerRadius = UDim.new(1, 0)
			end
		end
		playersLabel = cell("", "—/—", C.text, function(parent)
			local img = Instance.new("ImageLabel", parent)
			img.Size = UDim2.fromScale(1, 1)
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			img.Position = UDim2.fromScale(0.5, 0.5)
			img.BackgroundTransparency = 1
			img.ScaleType = Enum.ScaleType.Fit
			img.ResampleMode = Enum.ResamplerMode.Default
			img.Image = (_G.NXIcons and _G.NXIcons.username) or ""
			img.ImageColor3 = C.accent
			themed(img, "ImageColor3", "accent")
			task.spawn(function()
				if not _G.NXEsperaIcono("username", img) then return end
				if img and img.Parent then img.Image = _G.NXIcons.username end
			end)
		end, medir(("0"):rep(#maxJug), "/" .. maxJug))
		divider()
		pingLabel    = cell(nil, "— ms", C.text, function(parent)
			local img = Instance.new("ImageLabel", parent)
			-- Recortado sin márgenes: a 20 px mide 20x15 y pesa a la vista como el de jugadores.
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			img.Position = UDim2.fromScale(0.5, 0.5)
			img.Size = UDim2.fromOffset(20, 20)
			img.BackgroundTransparency = 1
			img.ScaleType = Enum.ScaleType.Fit
			img.ResampleMode = Enum.ResamplerMode.Default
			img.Image = (_G.NXIcons and _G.NXIcons.wifi) or ""
			img.ImageColor3 = C.accent
			themed(img, "ImageColor3", "accent")
			task.spawn(function()
				if not _G.NXEsperaIcono("wifi", img) then return end
				if img and img.Parent then img.Image = _G.NXIcons.wifi end
			end)
		end, medir("000", " ms"))
		divider()
		fpsLabel     = cell(nil, "— FPS", C.text, nil, medir("000", " FPS"))
		poner(playersLabel, "—", "/—"); poner(pingLabel, "—", " ms"); poner(fpsLabel, "—", " FPS")
		onRepaint(function()
			for lbl, l in pairs(lecturas) do
				if lbl.Parent then poner(lbl, l[1], l[2], l[3]) end
			end
		end)

		-- helper: botón de icono redondo (oscuro), con imagen (rbxassetid), dibujo
		-- vectorial (drawFn) o emoji. Prioridad: imagen > dibujo > emoji.
		local acciones                                       -- los botones van juntos, aparte de las cifras
		local function iconButton(emoji, imageId, onClick, bgColor, drawFn)
			order += 1
			if not acciones then
				acciones = Instance.new("Frame", hud)
				acciones.BackgroundTransparency = 1
				acciones.AutomaticSize = Enum.AutomaticSize.X
				acciones.Size = UDim2.fromOffset(0, 30)
				acciones.LayoutOrder = order
				local al = Instance.new("UIListLayout", acciones)
				al.FillDirection = Enum.FillDirection.Horizontal
				al.VerticalAlignment = Enum.VerticalAlignment.Center
				al.Padding = UDim.new(0, 4)
				al.SortOrder = Enum.SortOrder.LayoutOrder
			end
			local b = Instance.new("TextButton", acciones)
			b.Size = UDim2.fromOffset(30, 30)
			b.AutoButtonColor = false
			b.Text = ""
			b.LayoutOrder = order
			b.BackgroundTransparency = 1                     -- en reposo solo el icono; el fondo sale al pasar el cursor
			if bgColor then
				b.BackgroundColor3 = bgColor            -- color fijo (p.ej. blurple de Discord)
			else
				b.BackgroundColor3 = C.surfaceHover
				themed(b, "BackgroundColor3", "surfaceHover") -- se adapta al tema
			end
			local cc = Instance.new("UICorner", b); cc.CornerRadius = UDim.new(0, 8)
			local content
			if imageId and imageId ~= "" then
				content = Instance.new("ImageLabel", b)
				content.BackgroundTransparency = 1
				content.AnchorPoint = Vector2.new(0.5, 0.5)
				content.Position = UDim2.fromScale(0.5, 0.5)
				content.Size = UDim2.fromScale(0.72, 0.72)
				content.ScaleType = Enum.ScaleType.Fit
				content.Image = imageId
			elseif drawFn then
				content = Instance.new("Frame", b)
				content.BackgroundTransparency = 1
				content.AnchorPoint = Vector2.new(0.5, 0.5)
				content.Position = UDim2.fromScale(0.5, 0.5)
				content.Size = UDim2.fromScale(0.72, 0.72)
				pcall(drawFn, content)
			else
				content = Instance.new("TextLabel", b)
				content.BackgroundTransparency = 1
				content.Size = UDim2.fromScale(1, 1)
				content.Font = Enum.Font.GothamBold
				content.Text = emoji or "?"
				content.TextSize = 14
			end
			track(b.MouseButton1Click:Connect(onClick))
			local hi = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
			track(b.MouseEnter:Connect(function() motionTween(b, hi, { BackgroundTransparency = 0.35 }) end))
			track(b.MouseLeave:Connect(function() motionTween(b, hi, { BackgroundTransparency = 1 }) end))
			return b, content
		end

		-- DISCORD: usa el RPC LOCAL de la app Discord (puertos 6463-6472) para
		-- abrir el invite DIRECTO en la app, como tu otro script. Además copia
		-- el invite por si la app no estuviera abierta.
		local function openDiscord()
			if DISCORD_INVITE == "" then return end
			pcall(function() if clipboard then clipboard(DISCORD_INVITE) end end)
			local code = DISCORD_INVITE:match("([%w%-_]+)%s*$")   -- saca el código del invite
			if not code or not httpRequest then return end
			task.spawn(function()
				for port = 6463, 6472 do                          -- Discord escucha en uno de estos
					pcall(function()
						httpRequest({
							Url = "http://127.0.0.1:" .. port .. "/rpc?v=1",
							Method = "POST",
							Headers = {
								["Content-Type"] = "application/json",
								["Origin"] = "https://discord.com",
							},
							Body = HttpService:JSONEncode({
								cmd = "INVITE_BROWSER",
								args = { code = code },
								nonce = HttpService:GenerateGUID(false),
							}),
						})
					end)
				end
			end)
		end
		divider()
		local discBtn = iconButton(nil, DISCORD_LOGO_ID, openDiscord, nil, drawBubble)  -- fondo del tema (sin bloque morado)
		task.spawn(function()
			if not _G.NXEsperaIcono("discord", discBtn) then return end
			if discBtn and discBtn.Parent then
				local existing = discBtn:FindFirstChildOfClass("ImageLabel")
				if not existing then
					local img = Instance.new("ImageLabel", discBtn)
					img.BackgroundTransparency = 1
					img.AnchorPoint = Vector2.new(0.5, 0.5)
					img.Position = UDim2.fromScale(0.5, 0.5)
					img.Size = UDim2.fromScale(0.72, 0.72)
					img.ScaleType = Enum.ScaleType.Fit
					img.ResampleMode = Enum.ResamplerMode.Default
					img.Image = _G.NXIcons.discord
					img.ZIndex = discBtn.ZIndex + 1
					for _, ch in ipairs(discBtn:GetChildren()) do
						if ch:IsA("Frame") then ch:Destroy() end
					end
				else
					existing.Image = _G.NXIcons.discord
				end
			end
		end)
		-- ── BOTÓN TOGGLE MI TAG ──
		local TAG_ICON_ID = (_G.NXIcons and _G.NXIcons.tag_icon) or ""
		local myTagOn = store.ownTag ~= false
		local tagPanelLabel
		local tagBtn, tagBtnContent; tagBtn, tagBtnContent = iconButton(nil, TAG_ICON_ID, function()
			myTagOn = not myTagOn
			store.ownTag = myTagOn
			saveStore()
			if _G.NXHeadTags and _G.NXHeadTags.SetShowOwnTag then
				_G.NXHeadTags.SetShowOwnTag(myTagOn)
			end
			if tagBtnContent and tagBtnContent:IsA("ImageLabel") then
				tagBtnContent.ImageTransparency = myTagOn and 0 or 0.5
			end
			if tagPanelLabel then tagPanelLabel.Text = myTagOn and "Hide Tag" or "Show Tag" end
		end)
		if not myTagOn then
			if tagBtnContent and tagBtnContent:IsA("ImageLabel") then
				tagBtnContent.ImageTransparency = 0.5
			end
		end
		task.spawn(function()
			local tries = 0
			while not (_G.NXIcons and _G.NXIcons.tag_icon and _G.NXIcons.tag_icon ~= "") do
				tries = tries + 1
				if tries > 50 then return end
				task.wait(0.1)
			end
			if tagBtn and tagBtn.Parent then
				local existing = tagBtn:FindFirstChildOfClass("ImageLabel")
				if existing then
					existing.Image = _G.NXIcons.tag_icon
				else
					if tagBtnContent then tagBtnContent:Destroy() end   -- el "?" provisional
					local img = Instance.new("ImageLabel", tagBtn)
					img.BackgroundTransparency = 1
					img.AnchorPoint = Vector2.new(0.5, 0.5)
					img.Position = UDim2.fromScale(0.5, 0.5)
					img.Size = UDim2.fromScale(0.72, 0.72)
					img.ScaleType = Enum.ScaleType.Fit
					img.Image = _G.NXIcons.tag_icon
					img.ZIndex = tagBtn.ZIndex + 1
					tagBtnContent = img
				end
				if not myTagOn then
					local il = tagBtn:FindFirstChildOfClass("ImageLabel")
					if il then il.ImageTransparency = 0.5 end
				end
			end
		end)
		-- Tooltip flotante: DEBAJO del icono, centrado, separado 7 px del panel.
		-- Vive en el ScreenGui (no en el HUD) para no alterar su layout.
		local tagPanel = Instance.new("Frame", gui)
		tagPanel.Name = "TagPanel"
		tagPanel.AnchorPoint = Vector2.new(0.5, 0)
		tagPanel.AutomaticSize = Enum.AutomaticSize.X
		tagPanel.Size = UDim2.fromOffset(0, 26)
		tagPanel.BackgroundColor3 = C.bg
		themed(tagPanel, "BackgroundColor3", "bg")
		tagPanel.BackgroundTransparency = 1
		tagPanel.BorderSizePixel = 0
		tagPanel.Visible = false
		tagPanel.ZIndex = 50
		Instance.new("UICorner", tagPanel).CornerRadius = UDim.new(0, 6)
		local tpPad = Instance.new("UIPadding", tagPanel)
		tpPad.PaddingLeft = UDim.new(0, 10); tpPad.PaddingRight = UDim.new(0, 10)
		local tagPanelStroke = Instance.new("UIStroke", tagPanel)
		tagPanelStroke.Thickness = 1
		tagPanelStroke.Color = C.border
		themed(tagPanelStroke, "Color", "border")
		tagPanelStroke.Transparency = 1
		tagPanelLabel = Instance.new("TextLabel", tagPanel)
		tagPanelLabel.AutomaticSize = Enum.AutomaticSize.X
		tagPanelLabel.Size = UDim2.fromScale(0, 1)
		tagPanelLabel.BackgroundTransparency = 1
		tagPanelLabel.Font = Enum.Font.GothamMedium
		tagPanelLabel.TextSize = 12
		tagPanelLabel.TextXAlignment = Enum.TextXAlignment.Center
		tagPanelLabel.TextColor3 = C.text
		themed(tagPanelLabel, "TextColor3", "text")
		tagPanelLabel.TextTransparency = 1
		tagPanelLabel.ZIndex = 51
		tagPanelLabel.Text = myTagOn and "Hide Tag" or "Show Tag"
		local TIP_GAP, TIP_SLIDE = 7, 4
		local tipToken, tipBtn = 0, nil
		local function tipTo(show, btn, texto)
			if show then tipBtn = btn elseif tipBtn ~= btn then return end   -- ya se pasó a otro botón
			tipToken += 1
			local my = tipToken
			-- AbsolutePosition excluye el inset de la topbar de Roblox; con
			-- IgnoreGuiInset hay que restar el origen del propio ScreenGui.
			local o  = gui.AbsolutePosition
			local cx = btn.AbsolutePosition.X + btn.AbsoluteSize.X / 2 - o.X
			local y  = hud.AbsolutePosition.Y + hud.AbsoluteSize.Y + TIP_GAP - o.Y
			local ti = TweenInfo.new(0.16, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
			if show then
				tagPanelLabel.Text = texto
				tagPanel.Position = UDim2.fromOffset(cx, y - TIP_SLIDE)
				tagPanel.Visible = true
				TweenService:Create(tagPanel, ti, { Position = UDim2.fromOffset(cx, y), BackgroundTransparency = 0.05 }):Play()
				TweenService:Create(tagPanelLabel, ti, { TextTransparency = 0 }):Play()
				TweenService:Create(tagPanelStroke, ti, { Transparency = 0.4 }):Play()
			else
				TweenService:Create(tagPanel, ti, { Position = UDim2.fromOffset(cx, y - TIP_SLIDE), BackgroundTransparency = 1 }):Play()
				TweenService:Create(tagPanelLabel, ti, { TextTransparency = 1 }):Play()
				TweenService:Create(tagPanelStroke, ti, { Transparency = 1 }):Play()
				task.delay(0.17, function()
					if my == tipToken and tagPanel then tagPanel.Visible = false end
				end)
			end
		end
		track(tagBtn.MouseEnter:Connect(function() tipTo(true, tagBtn, myTagOn and "Hide Tag" or "Show Tag") end))
		track(tagBtn.MouseLeave:Connect(function() tipTo(false, tagBtn) end))
		track(discBtn.MouseEnter:Connect(function() tipTo(true, discBtn, "Discord") end))
		track(discBtn.MouseLeave:Connect(function() tipTo(false, discBtn) end))

		-- FPS (promediado) en vivo
		local frames, acc = 0, 0
		track(RunService.RenderStepped:Connect(function(dt)
			frames += 1; acc += dt
			if acc >= 0.5 then
				if fpsLabel then
					local fps = math.floor(frames / acc + 0.5)
					poner(fpsLabel, math.min(fps, 999), " FPS", (fps < 20 and "bad") or (fps < 30 and "warn") or nil)
				end
				frames, acc = 0, 0
			end
		end))
		-- ping + jugadores cada 1s (ahora SÍ cuenta los jugadores)
		task.spawn(function()
			while hud.Parent do
				local ok, ms = pcall(function() return math.floor((player:GetNetworkPing() or 0) * 1000 + 0.5) end)
				ms = ok and ms or 0
				poner(pingLabel, math.min(ms, 999), " ms", (ms >= 300 and "bad") or (ms >= 150 and "warn") or nil)
				if playersLabel then
					local mx = Players.MaxPlayers
					local cnt = #Players:GetPlayers()
					poner(playersLabel, cnt, (mx and mx > 0) and ("/" .. mx) or "")
				end
				task.wait(1)
			end
		end)
	end)

	-- ── 4) TP AL TOCAR EL TAG (robusto, por proyección a pantalla) ───────
	-- Respaldo por si la pill no recibe el clic: calcula dónde se dibuja cada tag
	-- y hace TP solo si el clic cae ENCIMA de él (margen de 8 px). Antes bastaba
	-- con pulsar a 60 px y saltaba sin querer. Cooldown anti-spam.
	track(UIS.InputBegan:Connect(function(input, gpe)
		if gpe then return end
		-- Mismo interruptor que los head tags: NXHeadTags.SetTeleportEnabled(true/false).
		local tags = _G.NXHeadTags
		if not (tags and tags.IsTeleportEnabled and tags.IsTeleportEnabled()) then return end
		if input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch then return end
		local cam = workspace.CurrentCamera
		if not cam then return end
		local folder = _G.NXCapa.buscar("NXHeadTags")
		local mouse = UIS:GetMouseLocation()
		local best, bestD
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= player and plr.Character then
				local head = plr.Character:FindFirstChild("Head")
				local hasTag = folder and folder:FindFirstChild("NXHeadTag_" .. plr.UserId)
				if head and hasTag then
					-- El tag va desplazado en el eje vertical de la CÁMARA (StudsOffset).
					local circulo = hasTag:FindFirstChild("Circle", true)
					local pill = hasTag:FindFirstChild("RolePill", true)
					local visto = (circulo and circulo.Visible) and circulo or pill
					local sp, on = cam:WorldToViewportPoint(head.Position + cam.CFrame.UpVector * hasTag.StudsOffset.Y)
					if on and visto and hasTag.Enabled then
						local dx, dy = math.abs(sp.X - mouse.X), math.abs(sp.Y - mouse.Y)
						local tam = visto.AbsoluteSize
						if dx <= tam.X / 2 + 8 and dy <= tam.Y / 2 + 8 and (not bestD or sp.Z < bestD) then
							bestD = sp.Z; best = plr          -- si se solapan, el más cercano a la cámara
						end
					end
				end
			end
		end
		if best then
			tags.Teleport(best)
		end
	end))
end)()

-- ╔══════════════════════════════════════════════════════════════════════╗
-- ║   PRISM TOPBAR ULTRA · cabecera premium (logo · divisiones · título) ║
-- ╠══════════════════════════════════════════════════════════════════════╣
-- ║  Capa ADITIVA y FINAL: corre DESPUÉS de PRISM LOOK + PRISM HUD, así    ║
-- ║  manda sobre la geometría del título. Arregla que el texto se SALGA    ║
-- ║  o se corte ilegible (título adaptativo full→corto→mini midiendo el    ║
-- ║  ancho REAL), añade un LOGO genérico (gema, siempre renderiza), pone   ║
-- ║  DIVISIONES en la barra, un borde neón sobre el título y un brillo     ║
-- ║  SMOOTH que recorre la cabecera. Todo temable (themed/onRepaint),      ║
-- ║  respeta Animaciones (ANIM) y se autolimpia con track(). IIFE: scope   ║
-- ║  propio, no suma locales al chunk (no toca el límite de 200 de Luau).  ║
-- ╚══════════════════════════════════════════════════════════════════════╝
;(function()
	local _S = _G.NXServices or {}
	local RunService  = _S.RunService or game:GetService("RunService")
	local TextService = game:GetService("TextService")

	-- ── 4) TÍTULO adaptativo: nunca se sale ni se corta ilegible. Mide el
	-- ancho REAL disponible y elige el texto MÁS LARGO que quepa entero.
	local FORMS = { "Roblox Profile Analyzer", "Profile Analyzer", "Analyzer", "NX" }
	title.Position       = UDim2.new(0, 14, 0, 0)
	title.Size           = UDim2.new(1, -124, 1, 0)
	title.TextTruncate   = Enum.TextTruncate.AtEnd
	title.TextXAlignment = Enum.TextXAlignment.Left
	local function widthOf(s)
		local ok, sz = pcall(function()
			return TextService:GetTextSize(s, title.TextSize, title.Font, Vector2.new(9999, 100)).X
		end)
		return ok and sz or (#s * 9)
	end
	local function fitTitle()
		local avail = title.AbsoluteSize.X - 4
		local chosen = FORMS[#FORMS]
		for _, t in ipairs(FORMS) do
			if widthOf(t) <= avail then chosen = t; break end
		end
		if title.Text ~= chosen then title.Text = chosen end
	end
	track(title:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() pcall(fitTitle) end))
	task.defer(function() pcall(fitTitle) end)


	-- ── 8) Sincronía con el TEMA EN VIVO (recalcula degradados de acento).
	-- ── 9) HUD: dentro de la franja superior de Roblox. La lista de jugadores
	-- nativa empieza justo debajo de esa franja, así que no se pisan.
	pcall(function()
		local hud = gui:FindFirstChild("PrismHUD")
		if not hud then return end
		local function colocar()
			local franja = GuiService:GetGuiInset().Y
			if franja <= 0 then franja = 58 end              -- aún sin calcular
			local alto = math.clamp(franja - 12, 38, 46)     -- 38 = mínimo del contenido
			hud.Size = UDim2.fromOffset(60, alto)
			hud.Position = UDim2.new(1, -16, 0, math.max(2, math.floor((franja - alto) / 2)))
		end
		colocar()
		track(GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(colocar))
	end)

end)()

-- ╔══════════════════════════════════════════════════════════════════════╗
-- ║   NX INTRO  ·  animación de bienvenida (logo NX + sonido suave)      ║
-- ╠══════════════════════════════════════════════════════════════════════╣
-- ║  Splash premium glass/neón que aparece SOLO la primera vez (se        ║
-- ║  recuerda con store.introSeen). Se apaga o se re-ve desde Ajustes ›   ║
-- ║  " Intro de inicio". API: _G.NXIntro.play(true) la fuerza,          ║
-- ║  _G.NXIntro.reset() la vuelve a marcar como NO vista.                 ║
-- ║  IIFE: registros aislados (no toca el límite de 200 locals).          ║
-- ╚══════════════════════════════════════════════════════════════════════╝
;(function()
	local SoundService = game:GetService("SoundService")
	local Debris       = game:GetService("Debris")

	-- Logo NX = el MISMO asset del header del panel.
	local LOGO_ID     = "rbxassetid://97974702902814"
	-- ── SONIDO de la intro · UN solo toque, suave ──
	-- Suena UNA sola vez al abrir la intro. Nada de doble tono (eso sonaba a
	-- timbre). Volumen bajo = discreto y agradable. Assets INTERNOS de Roblox
	-- (siempre disponibles, sin moderación).
	--  Para PROBAR otro, cambia SOUND_PACK por cualquier nombre de SOUND_PACKS.
	local SOUND_PACKS = {
		suave    = { id = "rbxasset://sounds/button.wav",              vol = 0.22, pitch = 0.95 },
		pop      = { id = "rbxasset://sounds/electronicpingshort.wav", vol = 0.22, pitch = 0.60 },
		profundo = { id = "rbxasset://sounds/bass.wav",               vol = 0.26, pitch = 1.05 },
		click    = { id = "rbxasset://sounds/clickfast.wav",          vol = 0.22, pitch = 0.95 },
		none     = { id = "",                                          vol = 0.00, pitch = 1.00 },
	}
	local SOUND_PACK  = "suave"   -- ← prueba: suave · pop · profundo · click · none (silencio)
	local SPLASH_NAME = "UtilityIntro"
	local accent      = (C and C.accent) or Color3.fromRGB(120, 220, 255)

	-- Tween local: la intro SIEMPRE anima cuando se reproduce (es algo puntual).
	local function tw(inst, t, style, dir, props)
		local info = TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out)
		local x = TweenService:Create(inst, info, props)
		x:Play()
		return x
	end

	-- ── Ocultar / revelar los paneles (Analyzer + Lista de jugadores) ──
	-- La intro va PRIMERO con los paneles ocultos; al final los paneles nacen
	-- del círculo con un "pop".
	local function setListaEnabled(on)
		pcall(function()
			local lista = _G.NXCapa.buscar("ListaJugadoresModerna")
			if lista then lista.Enabled = on end
		end)
	end
	local function hidePanels()
		pcall(function() gui.Enabled = false end)
		-- la Lista se crea DESPUÉS de este bloque; task.defer la oculta sin parpadeo
		task.defer(setListaEnabled, false)
	end
	local function popIn(frame)
		if not frame then return end
		pcall(function()
			local us = frame:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", frame)
			us.Scale = 0.9
			TweenService:Create(us, TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		end)
	end
	local function revealPanels()
		-- panel principal (con su "pop" de entrada)
		pcall(function()
			gui.Enabled = true
			if NXWin and NXWin.playOpenAnim then NXWin.playOpenAnim() end
		end)
		-- panel de la Lista de jugadores (con pop)
		setListaEnabled(true)
		pcall(function()
			local lista = _G.NXCapa.buscar("ListaJugadoresModerna")
			if lista then popIn(lista:FindFirstChild("Ventana")) end
		end)
	end

	local NXIntro = {}
	local playing = false
	local INTRO_REMOVED = false   -- ← interruptor: true = apaga la intro; false = ENCENDIDA

	function NXIntro.play()
		if INTRO_REMOVED then return end   -- si está apagada, no hace nada
		if playing then return end
		playing = true

		hidePanels()   -- la intro sale SOLA primero; los paneles esperan
		-- failsafe: pase lo que pase, los paneles vuelven (que nunca queden ocultos)
		task.delay(6, function()
			pcall(function() if not gui.Enabled then gui.Enabled = true end end)
			setListaEnabled(true)
		end)

		-- limpia cualquier splash previo (re-ejecución / replay)
		pcall(function()
			_G.NXCapa.limpiar(SPLASH_NAME)
		end)

		task.spawn(function()
			-- ── Capa propia, por encima de TODO (su propio ScreenGui) ──
			local sg = Instance.new("ScreenGui")
			sg.Name = SPLASH_NAME
			sg.AutoLocalize = false
			sg.ResetOnSpawn = false
			sg.IgnoreGuiInset = true
			sg.DisplayOrder = _G.NXCapa.TOPE
			sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			_G.NXCapa.montar(sg)

			-- (SIN fondo: la intro es SOLO el círculo flotando en el centro;
			-- NO oscurece la pantalla.)

			-- contenedor central (escala animada)
			local center = Instance.new("Frame")
			center.AnchorPoint = Vector2.new(0.5, 0.5)
			center.Position = UDim2.fromScale(0.5, 0.46)
			center.Size = UDim2.fromOffset(180, 200)
			center.BackgroundTransparency = 1
			center.ZIndex = 2
			center.Parent = sg
			local cScale = Instance.new("UIScale", center)
			cScale.Scale = 0.6

			local BASE = 124   -- diámetro del círculo

			-- halo neón CIRCULAR detrás de la moneda (gira JUNTO al disco en el efecto moneda)
			local halo = Instance.new("Frame")
			halo.AnchorPoint = Vector2.new(0.5, 0.5)
			halo.Position = UDim2.new(0.5, 0, 0, 70)
			halo.Size = UDim2.fromOffset(BASE + 18, BASE + 18)
			halo.BackgroundColor3 = accent
			halo.BackgroundTransparency = 1
			halo.BorderSizePixel = 0
			halo.ZIndex = 1
			halo.Parent = center
			Instance.new("UICorner", halo).CornerRadius = UDim.new(1, 0)

			-- la "moneda": círculo oscuro tipo badge M7 (gira en 3D)
			local coin = Instance.new("Frame")
			coin.AnchorPoint = Vector2.new(0.5, 0.5)
			coin.Position = UDim2.new(0.5, 0, 0, 70)
			coin.Size = UDim2.fromOffset(BASE, BASE)
			coin.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
			coin.BackgroundTransparency = 1
			coin.BorderSizePixel = 0
			coin.ClipsDescendants = true       -- mantiene el disco limpio al aplastarse
			coin.ZIndex = 2
			coin.Parent = center
			Instance.new("UICorner", coin).CornerRadius = UDim.new(1, 0)
			local cStroke = Instance.new("UIStroke", coin)
			cStroke.Color = accent
			cStroke.Thickness = 1.5
			cStroke.Transparency = 1

			-- WORDMARK "NX" limpio (SIN la barra del logo). Centrado tipo badge M7.
			-- (Tu imagen-logo trae la línea N/X incrustada; por eso aquí va texto.
			--  Si algún día subes un logo SIN la línea, cámbialo por un ImageLabel
			--  con LOGO_ID + ScaleType.Stretch y listo.)
			-- VA DENTRO de la moneda (hijo de coin): así las LETRAS "NX" GIRAN en
			-- perfecta sincronía con el disco (se aplastan junto con él, gratis).
			-- Lo único que se queda fijo es el tagline de abajo ("PROFILE ANALYZER").
			local wordmark = Instance.new("TextLabel", coin)
			wordmark.AnchorPoint = Vector2.new(0.5, 0.5)
			wordmark.Position = UDim2.fromScale(0.5, 0.5)
			wordmark.Size = UDim2.fromScale(0.72, 0.72)
			wordmark.BackgroundTransparency = 1
			wordmark.Text = "NX"
			wordmark.Font = Enum.Font.GothamBlack
			wordmark.TextColor3 = Color3.fromRGB(255, 255, 255)
			wordmark.TextScaled = true
			wordmark.TextTransparency = 1
			wordmark.ZIndex = 3

			-- tagline debajo
			local tag = Instance.new("TextLabel")
			tag.AnchorPoint = Vector2.new(0.5, 0)
			tag.Position = UDim2.new(0.5, 0, 0, 142)
			tag.Size = UDim2.fromOffset(280, 18)
			tag.BackgroundTransparency = 1
			tag.Font = Enum.Font.GothamMedium
			tag.Text = "P R O F I L E   A N A L Y Z E R"
			tag.TextSize = 12
			tag.TextColor3 = accent
			tag.TextTransparency = 1
			tag.ZIndex = 3
			tag.Parent = center

			-- ── SONIDO · helper local (2D) + pack elegido ──
			local SND = SOUND_PACKS[SOUND_PACK] or SOUND_PACKS.suave
			local function playTone(id, vol, pitch)
				if not id or id == "" then return end
				pcall(function()
					local snd = Instance.new("Sound")
					snd.SoundId       = id
					snd.Volume        = vol or 0.5
					snd.PlaybackSpeed = pitch or 1
					snd.Parent        = SoundService
					SoundService:PlayLocalSound(snd)
					Debris:AddItem(snd, 5)
				end)
			end

			-- ── ENTRADA "FLIP + ZOOM" · el logo CRECE desde pequeño mientras da
			--    una VUELTA horizontal completa (eje vertical), todo en un mismo
			--    movimiento. Easing ease-out (lo ideal para entradas: arranca con
			--    energía y asienta suave). El "NX" va dentro de la moneda → gira y
			--    crece con ella; disco + halo van sincronizados. El tagline NO se anima.
			local RunService = (_G.NXServices or {}).RunService or game:GetService("RunService")
			local SPIN_SECS, SPINS = 1.25, 1     -- una vuelta + zoom, ágil
			local START_SCALE = 0.35             -- tamaño inicial del logo (de aquí crece a 1)
			local spinConn
			local function startSpin()
				local t0 = os.clock()
				spinConn = track(RunService.RenderStepped:Connect(function()
					local p = (os.clock() - t0) / SPIN_SECS
					if p >= 1 then
						cScale.Scale = 1
						coin.Size = UDim2.fromOffset(BASE, BASE)
						halo.Size = UDim2.fromOffset(BASE + 18, BASE + 18)
						coin.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
						wordmark.TextColor3   = Color3.fromRGB(255, 255, 255)
						playTone(SND.id, SND.vol, SND.pitch)   -- SINCRONIZADO: suena justo al asentarse el logo
						if spinConn then spinConn:Disconnect(); spinConn = nil end
						return
					end
					-- ease-out cúbico: rápido al entrar, suave al asentar
					local s = 1 - (1 - p) ^ 3
					-- ZOOM: el logo crece de START_SCALE a 1 (cScale escala todo el conjunto)
					cScale.Scale = START_SCALE + (1 - START_SCALE) * s
					-- FLIP horizontal: una vuelta (escorzo de ancho con |cos|)
					local face = math.cos(s * SPINS * 2 * math.pi)   -- +1 cara · 0 canto · -1 dorso
					local w    = math.abs(face)
					local n    = (face + 1) * 0.5
					coin.Size = UDim2.fromOffset(math.max(BASE * w, BASE * 0.03), BASE)
					halo.Size = UDim2.fromOffset(math.max((BASE + 18) * w, (BASE + 18) * 0.03), BASE + 18)
					-- sombreado cara/dorso → la vuelta se siente real mientras crece
					local sh = 0.18 + 0.82 * n
					coin.BackgroundColor3 = Color3.fromRGB(math.floor(14 * sh), math.floor(14 * sh), math.floor(18 * sh))
					wordmark.TextColor3   = Color3.fromRGB(math.floor(255 * sh), math.floor(255 * sh), math.floor(255 * sh))
				end))
			end

			-- ── LÍNEA DE TIEMPO · entrada FLIP + ZOOM ──
			cScale.Scale = START_SCALE                 -- arranca pequeño
			-- el logo se MATERIALIZA rápido mientras ya crece y gira
			tw(halo,    0.30, Enum.EasingStyle.Quad, nil, { BackgroundTransparency = 0.72 })
			tw(coin,    0.28, Enum.EasingStyle.Quad, nil, { BackgroundTransparency = 0 })
			tw(cStroke, 0.32, Enum.EasingStyle.Quad, nil, { Transparency = 0.18 })
			tw(wordmark,0.28, Enum.EasingStyle.Quad, nil, { TextTransparency = 0 })

			startSpin()                                 -- flip + zoom · el sonido suena al aterrizar (ver driver)

			-- el tagline entra SOLO al final, cuando el logo ya se asienta (nunca gira)
			task.delay(SPIN_SECS * 0.72, function()
				tw(tag, 0.45, Enum.EasingStyle.Quad, nil, { TextTransparency = 0.12 })
			end)

			task.wait(SPIN_SECS + 0.2)

			-- ── SALIDA: del CÍRCULO nacen los paneles ──
			if spinConn then spinConn:Disconnect(); spinConn = nil end
			coin.Size = UDim2.fromOffset(BASE, BASE)

			-- los paneles aparecen con pop justo cuando el círculo se encoge y desaparece
			revealPanels()

			tw(cScale,  0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In, { Scale = 1.14 })
			tw(cStroke, 0.40, Enum.EasingStyle.Quad, nil, { Transparency = 1 })
			tw(wordmark, 0.40, Enum.EasingStyle.Quad, nil, { TextTransparency = 1 })
			tw(coin,    0.40, Enum.EasingStyle.Quad, nil, { BackgroundTransparency = 1 })
			tw(tag,     0.35, Enum.EasingStyle.Quad, nil, { TextTransparency = 1 })
			tw(halo,    0.40, Enum.EasingStyle.Quad, nil, { BackgroundTransparency = 1 })

			task.wait(0.5)
			if spinConn then spinConn:Disconnect(); spinConn = nil end
			pcall(function() sg:Destroy() end)
			playing = false
		end)
	end

	function NXIntro.reset()
		store.introSeen = false
		pcall(saveStore)
	end
	function NXIntro.setEnabled(on)
		store.introEnabled = on and true or false
		pcall(saveStore)
	end
	_G.NXIntro = NXIntro

	-- ── AUTO-ARRANQUE ──
	--  MODO PRUEBA: con TEST_FORCE = true la intro sale en CADA ejecución
	-- (ignora el "ya vista"). Cuando termines de probar, ponlo en false y
	-- volverá a salir SOLO la primera vez (recordado en ProfileAnalyzer_data.json).
	-- AUTO-ARRANQUE de la intro. TEST_FORCE = true → sale en CADA ejecución.
	-- Ponlo en false y saldrá SOLO la primera vez (recordado en el guardado).
	local TEST_FORCE = false
	if (not INTRO_REMOVED) and (store.introEnabled ~= false) and (TEST_FORCE or store.introSeen ~= true) then
		store.introSeen = true
		pcall(saveStore)
		NXIntro.play()
	end
	_G.NXBienvenida.iniciar()
end)()

-- ╔══════════════════════════════════════════════════════════════════════╗
-- ║   PRISM BOARD  ·  lista de jugadores propia (sustituye a la nativa)  ║
-- ╠══════════════════════════════════════════════════════════════════════╣
-- ║  Solo cambia la presentación: lee los mismos datos que la nativa      ║
-- ║  (Players, Teams y leaderstats), pero en orden alfabético; pulsar una  ║
-- ║  stat de la cabecera ordena por ella. Añade "Analyze" en cada fila.   ║
-- ║  La nativa vuelve al cerrar el Analyzer o en modo discreto, y si el   ║
-- ║  juego la tiene oculta, esta tampoco sale. IIFE: scope propio.        ║
-- ╚══════════════════════════════════════════════════════════════════════╝
;(function()
	local StarterGui = game:GetService("StarterGui")
	local Teams      = game:GetService("Teams")
	local DS         = _G.NXDS
	local LISTA      = Enum.CoreGuiType.PlayerList
	local MAX_STATS  = 4                                  -- mismo tope que la nativa
	local FILA, EQUIPO, CABECERA, GAP = 40, 26, 34, 2
	local MENU_W, MENU_CAB, OPCION = 204, 48, 32           -- menú de usuario
	local ANALYZE_W  = 68
	local NOMBRE_W   = 214                                -- hueco del avatar y el nombre

	-- ── 1) DATOS: lectura, orden y formato ───────────────────────────────
	local TIPOS = { IntValue = true, NumberValue = true, StringValue = true, BoolValue = true,
		IntConstrainedValue = true, DoubleConstrainedValue = true }
	local vistoN, visto = 0, {}                           -- orden de aparición de cada stat

	local function numero(v)
		local n = type(v) ~= "boolean" and tonumber(v) or nil
		if n and n == n then return n end
		return nil
	end

	local function leerStats(plr)
		local vals, defs = {}, {}
		local ls = plr:FindFirstChild("leaderstats")
		if ls then
			for _, s in ipairs(ls:GetChildren()) do
				if TIPOS[s.ClassName] and vals[s.Name] == nil then
					if not visto[s.Name] then vistoN = vistoN + 1; visto[s.Name] = vistoN end
					local pr = s:FindFirstChild("Priority")
					vals[s.Name] = s.Value
					defs[#defs + 1] = { name = s.Name, id = visto[s.Name],
						primary = s:FindFirstChild("IsPrimary") ~= nil,
						priority = pr and TIPOS[pr.ClassName] and numero(pr.Value) or 0 }
				end
			end
		end
		return vals, defs
	end

	local function ordenStats(a, b)
		if a.primary ~= b.primary then return a.primary end
		if a.priority ~= b.priority then return a.priority < b.priority end
		return a.id < b.id
	end

	local ordenPor, ascendente = nil, false               -- columna elegida al pulsar la cabecera

	-- Nombre visible sin mayúsculas ni tildes, para que "Ángel" vaya con la A.
	local function claveNombre(txt)
		local ok, nfd = pcall(utf8.nfdnormalize, txt)
		return ((ok and nfd or txt):gsub("[\204\205][\128-\191]", ""):lower())
	end

	-- Sin stat elegida (main = nil) manda el nombre. Con ella: números, textos y sin dato.
	local function ordenJugadores(a, b)
		local na, nb = numero(a.main), numero(b.main)
		local ca = na and 1 or (a.main ~= nil and 2 or 3)
		local cb = nb and 1 or (b.main ~= nil and 2 or 3)
		if ca ~= cb then return ca < cb end
		if ca == 1 and na ~= nb then
			if ascendente then return na < nb end
			return na > nb
		end
		if ca == 2 and tostring(a.main) ~= tostring(b.main) then return tostring(a.main) > tostring(b.main) end
		if a.clave ~= b.clave then return a.clave < b.clave end
		return a.name:lower() < b.name:lower()
	end

	local function ordenEquipos(a, b)
		if a.neutral ~= b.neutral then return b.neutral end
		if a.total ~= b.total then return a.total > b.total end
		return claveNombre(a.name) < claveNombre(b.name)
	end

	local function formato(v)
		if v == nil then return "-" end
		local n = type(v) == "number" and v or nil
		if not n then return tostring(v) end
		if n ~= n or n == math.huge or n == -math.huge then return tostring(n) end
		local abs, signo = math.abs(n), n < 0 and "-" or ""
		if abs >= 1e18 then return string.format("%.2e", n) end
		for _, u in ipairs({ { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e5, "K" } }) do
			if abs >= u[1] then
				local div = u[2] == "K" and 1e3 or u[1]
				return signo .. (string.format("%.1f", math.floor(abs / div * 10) / 10):gsub("%.0$", "")) .. u[2]
			end
		end
		local txt = abs == math.floor(abs) and string.format("%d", abs)
			or (string.format("%.2f", abs):gsub("0+$", ""):gsub("%.$", ""))
		return signo .. (txt:gsub("^(%d+)(%d%d%d)", "%1,%2"))
	end

	-- ── 2) VENTANA ───────────────────────────────────────────────────────
	local board = Instance.new("ScreenGui")
	board.Name = "PrismBoard"
	board.AutoLocalize = false
	board.ResetOnSpawn = false
	board.IgnoreGuiInset = true
	board.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	board.DisplayOrder = gui.DisplayOrder - 2             -- por debajo de las dos ventanas
	board.Enabled = false

	local function texto(parent, size, font, role, align)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Font = font
		t.TextSize = size
		t.TextXAlignment = align or Enum.TextXAlignment.Left
		t.TextTruncate = Enum.TextTruncate.AtEnd
		t.Text = ""
		themed(t, "TextColor3", role)
		t.Parent = parent
		return t
	end
	local function boton(parent, txt)
		local b = Instance.new("TextButton")
		b.AutoButtonColor = false
		b.BorderSizePixel = 0
		b.Font = Enum.Font.GothamBold
		b.TextSize = 12
		b.TextTruncate = Enum.TextTruncate.AtEnd          -- nunca se sale del botón
		b.Text = txt
		themed(b, "BackgroundColor3", "neutral")
		themed(b, "TextColor3", "text")
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
		local s = Instance.new("UIStroke", b)
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Transparency = 0.35
		themed(s, "Color", "accent")
		DS.interact(b, "neutral")
		b.Parent = parent
		return b
	end

	-- Capas: la tabla (CAPA.tabla) va siempre por encima de su menú (CAPA.menu).
	local CAPA = { menu = 1, tabla = 10 }
	local function tarjeta(nombre, capa)
		local f = Instance.new("Frame")
		f.Name = nombre
		f.ZIndex = capa
		f.AnchorPoint = Vector2.new(1, 0)
		f.BorderSizePixel = 0
		f.BackgroundTransparency = DS.VIDRIO.tabla
		themed(f, "BackgroundColor3", "bg")
		Instance.new("UICorner", f).CornerRadius = UDim.new(0, 10)
		DS.vidrio(f, 10)
		local borde = Instance.new("UIStroke", f)
		borde.Transparency = 0.6
		themed(borde, "Color", "border")
		f.Parent = board
		return f
	end
	local panel = tarjeta("Panel", CAPA.tabla)
	_G.NXEntrada.esconder(4, -12, panel)

	local titulo = texto(panel, 13, Enum.Font.GothamBold, "text")
	titulo.Position = UDim2.fromOffset(12, 0)
	local linea = Instance.new("Frame", panel)            -- separa la cabecera de las filas
	linea.BorderSizePixel = 0
	linea.BackgroundTransparency = 0.5
	linea.Size = UDim2.new(1, -20, 0, 1)
	linea.Position = UDim2.fromOffset(10, CABECERA - 2)
	themed(linea, "BackgroundColor3", "border")

	local lista = Instance.new("ScrollingFrame")
	lista.Name = "Lista"
	lista.BackgroundTransparency = 1
	lista.BorderSizePixel = 0
	lista.Position = UDim2.fromOffset(0, CABECERA)
	lista.Size = UDim2.new(1, 0, 1, -CABECERA - 6)
	lista.ScrollBarThickness = 4
	lista.ScrollingDirection = Enum.ScrollingDirection.Y
	themed(lista, "ScrollBarImageColor3", "accent")
	lista.Parent = panel
	local orden = Instance.new("UIListLayout", lista)
	orden.SortOrder = Enum.SortOrder.LayoutOrder
	orden.Padding = UDim.new(0, GAP)

	-- Columnas de stats: mismas posiciones en cabecera, equipos y filas.
	local ancho, statW, nStats = 0, 66, 0
	local function columnas(parent, cols, alto, role)
		for i = 1, MAX_STATS do
			local l = cols[i]
			if i <= nStats and not l then
				l = texto(parent, 12, Enum.Font.GothamMedium, role, Enum.TextXAlignment.Center)
				cols[i] = l
			end
			if l then
				l.Visible = i <= nStats
				l.Size = UDim2.fromOffset(statW - 4, alto)
				l.Position = UDim2.new(1, -(ANALYZE_W + 14) - (nStats - i + 1) * statW, 0, 0)
			end
		end
	end
	local function anchoNombre(x) return math.max(20, ancho - x - nStats * statW - ANALYZE_W - 18) end

	-- ── 3) FILAS ─────────────────────────────────────────────────────────
	local filas, secciones, cabeceraCols = {}, {}, {}
	local sucio, parado, menuDe = false, false, nil
	local sincronizar
	local function marcar()
		if sucio or parado then return end
		sucio = true
		task.delay(0.15, function()                       -- agrupa ráfagas de cambios
			sucio = false
			if not parado and board.Enabled then sincronizar() end
		end)
	end
	local function soltar(conns)
		for _, c in ipairs(conns) do c:Disconnect() end
		table.clear(conns)
	end
	local function aviso(msg)
		if _G.NXToast then pcall(_G.NXToast, "shield", msg) end
	end

	-- Mismo camino que el botón "Analizar" del menú rápido.
	local function analizar(plr)
		if NXWin.analyzing then aviso("Ya hay un análisis en curso."); return end
		_G.NXAnalyze(tostring(plr.UserId), "quick")
	end

	-- Menú de usuario: las acciones que daba la lista nativa al pulsar un nombre.
	-- Se abre a la IZQUIERDA de la tabla, a la altura de la fila, sin pisarla.
	local menu = tarjeta("Acciones", CAPA.menu)
	menu.Active = true                                    -- no deja pasar el clic al juego
	menu.Visible = false
	local menuNombre = texto(menu, 13, Enum.Font.GothamBold, "text")
	menuNombre.Position = UDim2.fromOffset(12, 7)
	menuNombre.Size = UDim2.new(1, -24, 0, 18)
	local menuUsuario = texto(menu, 12, Enum.Font.GothamMedium, "subtext")
	menuUsuario.Position = UDim2.fromOffset(12, 24)
	menuUsuario.Size = UDim2.new(1, -24, 0, 16)
	local acciones = {}
	for i, t in ipairs({ "Ver avatar", "Añadir amigo", "Bloquear", "Denunciar" }) do
		local b = boton(menu, t)
		b.Size = UDim2.new(1, -16, 0, OPCION - 4)
		b.Position = UDim2.fromOffset(8, MENU_CAB + (i - 1) * OPCION)
		b.TextXAlignment = Enum.TextXAlignment.Left
		local pd = Instance.new("UIPadding", b)
		pd.PaddingLeft = UDim.new(0, 10); pd.PaddingRight = UDim.new(0, 10)
		acciones[i] = b
	end
	local menuFilaY, menuTween = 0, nil                   -- Y de la fila dentro de la lista
	-- Fondo suave en tu fila; más marcado en la fila con el menú abierto.
	local resaltado
	local function resaltar(plr)
		local rec = plr and filas[plr]
		if not rec then return end
		rec.fondo.Visible = plr == player or plr == menuDe
		rec.fondo.BackgroundTransparency = plr == menuDe and 0.82 or 0.92
	end
	local function colocarMenu(entrada)
		if resaltado ~= menuDe then
			local antes = resaltado
			resaltado = menuDe
			resaltar(antes); resaltar(menuDe)
		end
		if menuTween then menuTween:Cancel(); menuTween = nil end
		if not menuDe then
			_G.NXEntrada.salir(board, 0, { menu }, function() menu.Visible = false end)
			return
		end
		_G.NXEntrada.cancelar(menu)                       -- reabierto mientras se cerraba
		menu.Visible = true
		local alto = MENU_CAB + (acciones[2].Visible and #acciones or 1) * OPCION + 4
		local arriba = panel.Position.Y.Offset
		local y = arriba + math.clamp(CABECERA + menuFilaY - lista.CanvasPosition.Y,
			CABECERA, math.max(CABECERA, panel.Size.Y.Offset - FILA))
		y = math.max(arriba, math.min(y, board.AbsoluteSize.Y - alto - 8))
		local destino = UDim2.new(1, panel.Position.X.Offset - ancho - 8, 0, y)
		menu.Size = UDim2.fromOffset(MENU_W, alto)
		if entrada and ANIM.enabled then                  -- sale de detrás de la tabla
			menu.Position = UDim2.new(1, destino.X.Offset + 24, 0, y)
			menuTween = motionTween(menu, DS.motion.base, { Position = destino })
		else
			menu.Position = destino
		end
	end
	lista:GetPropertyChangedSignal("CanvasPosition"):Connect(function() colocarMenu() end)
	local esAmigo, bloqueado = false, false
	local function nativo(nombre, plr)
		_G.NXCapa.ceder()                                 -- que el aviso de Roblox se vea
		if not pcall(function() StarterGui:SetCore(nombre, plr) end) then
			_G.NXCapa.volver()
			aviso("Roblox no permitió abrir esa opción.")
		end
	end
	acciones[1].Activated:Connect(function()
		local plr = menuDe
		if not plr then return end
		_G.NXCapa.ceder()
		if not pcall(function() GuiService:InspectPlayerFromUserId(plr.UserId) end) then
			_G.NXCapa.volver()
			aviso("Roblox no permitió abrir esa opción.")
		end
	end)
	-- El menú se cierra al elegir: al reabrirlo se vuelve a leer el estado real.
	acciones[2].Activated:Connect(function()
		local plr, rec = menuDe, menuDe and filas[menuDe]
		if not rec then return end
		if not esAmigo and rec.estado == "FriendRequestSent" then
			aviso("Ya le enviaste una solicitud a @" .. plr.Name .. ".")
			return
		end
		menuDe = nil
		colocarMenu()
		nativo(esAmigo and "PromptUnfriend" or "PromptSendFriendRequest", plr)
	end)
	acciones[3].Activated:Connect(function()
		local plr = menuDe
		if not plr then return end
		menuDe = nil
		colocarMenu()
		nativo(bloqueado and "PromptUnblockPlayer" or "PromptBlockPlayer", plr)
	end)
	-- Denunciar: abre el menú Esc, que siempre empieza en "Personas". Ahí cada jugador
	-- tiene su bandera de denuncia; pulsarla y enviarla es cosa del usuario.
	-- Si el menú Esc no se puede abrir: la ventana de reporte del Analyzer.
	local function esperar(seg, cond)
		local t0 = os.clock()
		repeat
			local ok, v = pcall(cond)
			if ok and v then return v end
			task.wait()                                   -- cada fotograma: sin esperas visibles
		until os.clock() - t0 >= seg
		return nil
	end
	local function menuAbierto() return GuiService.MenuIsOpen end
	local function denunciar(plr)
		local datos = { UserId = plr.UserId, Username = plr.Name, DisplayName = plr.DisplayName }
		_G.NXCapa.ceder()
		for _, tecla in ipairs({
			function()
				local vim = game:GetService("VirtualInputManager")
				vim:SendKeyEvent(true, Enum.KeyCode.Escape, false, game)
				vim:SendKeyEvent(false, Enum.KeyCode.Escape, false, game)
			end,
			function() keypress(0x1B); task.wait(0.05); keyrelease(0x1B) end,
		}) do
			if menuAbierto() then break end
			if pcall(tecla) then esperar(0.8, menuAbierto) end
		end
		if menuAbierto() then
			-- Aviso de Roblox: se ve por encima del menú Esc.
			pcall(function()
				StarterGui:SetCore("SendNotification", {
					Title = "Denunciar a @" .. datos.Username,
					Text = "Pulsa la bandera junto a su nombre.",
					Duration = 8,
				})
			end)
			return
		end
		_G.NXCapa.volver()
		if parado then return end
		_G.NXPlus.reportar(datos)
	end
	acciones[4].Activated:Connect(function()
		local plr = menuDe
		if not plr then return end
		menuDe = nil
		colocarMenu()
		task.spawn(denunciar, plr)
	end)

	local function leerAmistad(plr, rec)
		local ok, amigo = pcall(function() return player:IsFriendsWith(plr.UserId) end)
		-- IsFriendsWith guarda su respuesta toda la sesión: mandan el estado en vivo
		-- (si el executor lo permite) y los avisos de amistad de Roblox (rec.fijo).
		if rec.fijo ~= nil then ok, amigo = true, rec.fijo end
		local okE, estado = pcall(function() return player:GetFriendStatus(plr).Name end)
		rec.estado = okE and estado ~= "Unknown" and estado or nil
		if rec.estado then ok, amigo = true, rec.estado == "Friend" end
		if not ok then return end
		rec.amigo = amigo
		if not parado and filas[plr] == rec then rec.aro.Enabled = amigo end
	end
	local function pintarOpciones(plr, rec)
		local listo = plr ~= player and rec.amigo ~= nil
		if listo then
			local ok, ids = pcall(function() return StarterGui:GetCore("GetBlockedUserIds") end)
			esAmigo = rec.amigo
			bloqueado = ok and type(ids) == "table" and table.find(ids, plr.UserId) ~= nil
			acciones[2].Text = (esAmigo and "Eliminar amigo")
				or (rec.estado == "FriendRequestSent" and "Solicitud enviada")
				or (rec.estado == "FriendRequestReceived" and "Aceptar solicitud")
				or "Añadir amigo"
			acciones[3].Text = bloqueado and "Desbloquear" or "Bloquear"
		end
		for i = 2, #acciones do acciones[i].Visible = listo end
	end
	local function amistadCambio(plr, amigo)              -- aviso de Roblox: se hicieron o dejaron de ser amigos
		local rec = plr and filas[plr]
		if parado or not rec then return end
		rec.fijo, rec.amigo, rec.estado = amigo, amigo, nil
		rec.aro.Enabled = amigo
		if menuDe == plr then pintarOpciones(plr, rec) end
	end
	local function abrirMenu(plr)
		menuDe = menuDe ~= plr and plr or nil
		if menuDe then
			local rec = filas[plr]
			pintarOpciones(plr, rec)                      -- con lo ya sabido, al instante
			if plr ~= player then
				task.spawn(function()
					leerAmistad(plr, rec)
					if parado or menuDe ~= plr then return end
					if rec.amigo == nil then rec.amigo = false end
					local antes = acciones[2].Visible
					pintarOpciones(plr, rec)
					if acciones[2].Visible ~= antes then colocarMenu() end
				end)
			end
		end
		sincronizar()
		colocarMenu(true)
	end

	-- Vuelve a escuchar los leaderstats cuando cambia su estructura.
	local function vigilarStats(plr, rec)
		soltar(rec.stats)
		local function oir(sig, fn) rec.stats[#rec.stats + 1] = sig:Connect(fn) end
		local function estructura() vigilarStats(plr, rec); marcar() end
		local ls = plr:FindFirstChild("leaderstats")
		if not ls then return end
		oir(ls.ChildAdded, estructura)
		oir(ls.ChildRemoved, estructura)
		for _, s in ipairs(ls:GetChildren()) do
			if TIPOS[s.ClassName] then
				oir(s:GetPropertyChangedSignal("Value"), marcar)
				oir(s:GetPropertyChangedSignal("Name"), marcar)
				oir(s.ChildAdded, estructura)
				oir(s.ChildRemoved, estructura)
				local pr = s:FindFirstChild("Priority")
				if pr and TIPOS[pr.ClassName] then oir(pr:GetPropertyChangedSignal("Value"), marcar) end
			end
		end
	end

	local function alta(plr)
		if filas[plr] or parado then return end
		local rec = { conns = {}, stats = {}, cols = {} }
		filas[plr] = rec
		local f = Instance.new("TextButton")
		f.Name = plr.Name
		f.Text = ""
		f.AutoButtonColor = false
		f.BorderSizePixel = 0
		f.BackgroundTransparency = 1
		f.Size = UDim2.new(1, 0, 0, FILA)
		themed(f, "BackgroundColor3", "text")
		DS.interact(f, "text", "ghost")
		rec.fila = f

		rec.fondo = Instance.new("Frame", f)
		rec.fondo.BorderSizePixel = 0
		rec.fondo.ZIndex = 0
		rec.fondo.Size = UDim2.new(1, -12, 1, 0)
		rec.fondo.Position = UDim2.fromOffset(6, 0)
		themed(rec.fondo, "BackgroundColor3", "accent")
		Instance.new("UICorner", rec.fondo).CornerRadius = UDim.new(0, 8)
		resaltar(plr)

		rec.franja = Instance.new("Frame", f)              -- color del equipo
		rec.franja.BorderSizePixel = 0
		rec.franja.Size = UDim2.fromOffset(3, FILA - 10)
		rec.franja.Position = UDim2.fromOffset(3, 5)

		local av = Instance.new("ImageLabel", f)
		av.Size = UDim2.fromOffset(30, 30)
		av.Position = UDim2.fromOffset(12, 5)
		av.BorderSizePixel = 0
		_G.NXFoto(av, plr.UserId)
		themed(av, "BackgroundColor3", "surface")
		Instance.new("UICorner", av).CornerRadius = UDim.new(1, 0)
		rec.aro = Instance.new("UIStroke", av)             -- aro = amigo
		rec.aro.Thickness = 1.4
		rec.aro.Enabled = false
		themed(rec.aro, "Color", "good")

		rec.nombre = texto(f, 14, Enum.Font.GothamMedium, plr == player and "accent" or "text")
		rec.nombre.Position = UDim2.fromOffset(52, 4)
		rec.usuario = texto(f, 11, Enum.Font.Gotham, "subtext")
		rec.usuario.Position = UDim2.fromOffset(52, 21)

		local b = boton(f, "Analyze")
		b.Name = "Analyze"
		b.Size = UDim2.fromOffset(ANALYZE_W, 26)
		b.Position = UDim2.new(1, -(ANALYZE_W + 10), 0, (FILA - 26) / 2)
		b.Activated:Connect(function() analizar(plr) end)
		f.Activated:Connect(function() abrirMenu(plr) end)
		f.Parent = lista

		local function oir(sig, fn) rec.conns[#rec.conns + 1] = sig:Connect(fn) end
		local function hijo(c)
			if c.Name == "leaderstats" then vigilarStats(plr, rec); marcar() end
		end
		oir(plr.ChildAdded, hijo)
		oir(plr.ChildRemoved, hijo)
		for _, p in ipairs({ "Team", "Neutral", "DisplayName", "MembershipType" }) do
			oir(plr:GetPropertyChangedSignal(p), marcar)
		end
		vigilarStats(plr, rec)
		if plr ~= player then task.spawn(leerAmistad, plr, rec) end
		marcar()
	end
	local function baja(plr)
		local rec = filas[plr]
		if not rec then return end
		filas[plr] = nil
		if menuDe == plr then menuDe = nil end
		soltar(rec.conns); soltar(rec.stats)
		rec.fila:Destroy()
		marcar()
	end

	local function seccion(clave)
		local s = secciones[clave]
		if s then return s end
		s = { cols = {}, frame = Instance.new("Frame") }
		s.frame.BorderSizePixel = 0
		s.frame.BackgroundTransparency = 0.75
		s.frame.Size = UDim2.new(1, 0, 0, EQUIPO)
		s.nombre = texto(s.frame, 12, Enum.Font.GothamBold, "text")
		s.nombre.Position = UDim2.fromOffset(12, 0)
		s.frame.Parent = lista
		secciones[clave] = s
		return s
	end

	-- ── 4) PINTADO ───────────────────────────────────────────────────────
	-- Los avisos salen por la misma esquina: siempre debajo del HUD y de la tabla.
	local function ubicarAvisos()
		local avisos = gui:FindFirstChild("NXBroadcast")
		if not avisos then return end
		local franja = GuiService:GetGuiInset().Y
		if franja <= 0 then franja = 58 end
		local y = math.max(franja, 40) + 6
		if board.Enabled then y = y + panel.Size.Y.Offset + 8 end
		avisos.Position = UDim2.new(1, -16, 0, y)
		avisos.Size = UDim2.new(0, avisos.Size.X.Offset, 1, -(y + 16))
	end
	-- Pulsar una stat de la cabecera ordena por ella: mayor → menor → alfabético.
	local statsVis = {}
	local function cabeceraOrdenable(i)
		local l = cabeceraCols[i]
		if l:GetAttribute("ordenable") then return end
		l:SetAttribute("ordenable", true)
		l.Active = true
		l.InputBegan:Connect(function(input)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch then return end
			local s = statsVis[i]
			if not s then return end
			if ordenPor ~= s then ordenPor, ascendente = s, false
			elseif not ascendente then ascendente = true
			else ordenPor, ascendente = nil, false end
			sincronizar()
		end)
	end
	sincronizar = function()
		if parado then return end
		-- stats de todos los jugadores → columnas
		local porNombre, stats, jugadores = {}, {}, {}
		for plr, rec in pairs(filas) do
			local vals, defs = leerStats(plr)
			jugadores[#jugadores + 1] = { plr = plr, rec = rec, vals = vals, name = plr.Name,
				clave = claveNombre(plr.DisplayName) }
			for _, d in ipairs(defs) do
				local g = porNombre[d.name]
				if not g then
					porNombre[d.name] = d
					stats[#stats + 1] = d
				else
					g.primary = g.primary or d.primary
					g.priority = math.max(g.priority, d.priority)
				end
			end
		end
		table.sort(stats, ordenStats)
		nStats = math.min(#stats, MAX_STATS)
		table.clear(statsVis)
		for i = 1, nStats do statsVis[i] = stats[i].name end
		if ordenPor and not table.find(statsVis, ordenPor) then ordenPor, ascendente = nil, false end
		if ordenPor then
			for _, j in ipairs(jugadores) do j.main = j.vals[ordenPor] end
		end
		table.sort(jugadores, ordenJugadores)

		-- tamaño y sitio: bajo la barra HUD, con su mismo margen derecho
		local vp = board.AbsoluteSize
		local franja = GuiService:GetGuiInset().Y
		if franja <= 0 then franja = 58 end
		local maxW = math.max(240, vp.X * 0.5)
		statW = 66
		if NOMBRE_W + ANALYZE_W + nStats * statW > maxW then statW = 50 end
		ancho = math.min(maxW, NOMBRE_W + ANALYZE_W + nStats * statW)

		titulo.Text = "Jugadores  " .. #jugadores .. "/" .. Players.MaxPlayers
		titulo.Size = UDim2.fromOffset(anchoNombre(12), CABECERA)
		columnas(panel, cabeceraCols, CABECERA, "subtext")
		for i = 1, nStats do
			cabeceraCols[i].Text = (statsVis[i] == ordenPor and (ascendente and "↑ " or "↓ ") or "") .. statsVis[i]
			cabeceraOrdenable(i)
		end

		-- equipos (solo si el juego los tiene)
		local equipos, grupos, grupoDe = Teams:GetTeams(), {}, {}
		if #equipos > 0 then
			for _, t in ipairs(equipos) do
				local g = { clave = t, name = t.Name, color = t.TeamColor.Color, neutral = false, total = 0, lista = {} }
				grupos[#grupos + 1] = g
				grupoDe[t] = g
			end
		end
		local libre = { clave = "neutral", name = "Neutral", neutral = true, total = 0, lista = {} }
		for _, j in ipairs(jugadores) do
			local g = (not j.plr.Neutral and j.plr.Team and grupoDe[j.plr.Team]) or libre
			g.lista[#g.lista + 1] = j
			g.total = g.total + (numero(j.main) or 0)
		end
		if #libre.lista > 0 then grupos[#grupos + 1] = libre end
		table.sort(grupos, ordenEquipos)

		local n, alto, usadas = 0, 0, {}
		for _, g in ipairs(grupos) do
			if #equipos > 0 then
				local s = seccion(g.clave)
				usadas[g.clave] = true
				n = n + 1
				s.frame.LayoutOrder = n
				s.frame.BackgroundColor3 = g.color or C.neutral
				s.nombre.Text = g.name
				s.nombre.Size = UDim2.fromOffset(anchoNombre(12), EQUIPO)
				columnas(s.frame, s.cols, EQUIPO, "text")
				for i = 1, nStats do
					local suma
					for _, j in ipairs(g.lista) do
						local v = numero(j.vals[stats[i].name])
						if v then suma = (suma or 0) + v end
					end
					s.cols[i].Text = suma and formato(suma) or ""
				end
				alto = alto + EQUIPO + GAP
			end
			for _, j in ipairs(g.lista) do
				local rec, plr = j.rec, j.plr
				n = n + 1
				rec.fila.LayoutOrder = n
				rec.franja.Visible = g.color ~= nil
				if g.color then rec.franja.BackgroundColor3 = g.color end
				rec.nombre.Text = plr.DisplayName
					.. (plr.HasVerifiedBadge and " " .. utf8.char(0xE000) or "")
					.. (plr.MembershipType == Enum.MembershipType.Premium and " " .. utf8.char(0xE001) or "")
				rec.nombre.Size = UDim2.fromOffset(anchoNombre(52), 18)
				rec.usuario.Text = "@" .. plr.Name
				rec.usuario.Size = UDim2.fromOffset(anchoNombre(52), 14)
				columnas(rec.fila, rec.cols, FILA, "text")
				for i = 1, nStats do rec.cols[i].Text = formato(j.vals[stats[i].name]) end
				if menuDe == plr then
					menuFilaY = alto
					menuNombre.Text = plr.DisplayName
					menuUsuario.Text = "@" .. plr.Name
				end
				alto = alto + FILA + GAP
			end
		end
		for clave, s in pairs(secciones) do
			if not usadas[clave] then s.frame:Destroy(); secciones[clave] = nil end
		end

		lista.CanvasSize = UDim2.fromOffset(0, alto)
		panel.Size = UDim2.fromOffset(ancho, math.min(CABECERA + 6 + alto, math.max(120, vp.Y * 0.55)))
		panel.Position = UDim2.new(1, -16, 0, math.max(franja, 40) + 6)
		colocarMenu()
		ubicarAvisos()
	end

	-- ── 5) RELEVO CON LA NATIVA ──────────────────────────────────────────
	-- juegoQuiere = si el juego tiene la lista activada. Solo se oculta la nativa
	-- mientras la propia está en uso, y se devuelve tal y como estaba.
	local juegoQuiere = StarterGui:GetCoreGuiEnabled(LISTA)
	local abierta, propios = true, 0
	local function nativaActiva() return StarterGui:GetCoreGuiEnabled(LISTA) end
	local function aplicar()
		if parado then return end
		local usar = juegoQuiere and gui.Enabled
		if usar and nativaActiva() then
			propios = propios + 1
			if not pcall(function() StarterGui:SetCoreGuiEnabled(LISTA, false) end) then propios = propios - 1 end
			usar = not nativaActiva()                     -- nunca las dos a la vez
		elseif not usar and juegoQuiere and not nativaActiva() then
			pcall(function() StarterGui:SetCoreGuiEnabled(LISTA, true) end)
		end
		board.Enabled = usar and abierta
		if board.Enabled then sincronizar() else ubicarAvisos() end
	end
	local conns = {}
	local function oir(sig, fn) conns[#conns + 1] = sig:Connect(fn) end
	oir(StarterGui.CoreGuiChangedSignal, function(tipo, activo)
		if tipo ~= LISTA and tipo ~= Enum.CoreGuiType.All then return end
		if activo then
			juegoQuiere = true
		elseif tipo == LISTA and propios > 0 then
			propios = propios - 1                         -- la ocultamos nosotros
			return
		else
			juegoQuiere = false
		end
		aplicar()
	end)
	for nombre, amigo in pairs({ PlayerFriendedEvent = true, PlayerUnfriendedEvent = false }) do
		pcall(function()
			oir(StarterGui:GetCore(nombre).Event, function(plr) amistadCambio(plr, amigo) end)
		end)
	end
	oir(gui:GetPropertyChangedSignal("Enabled"), aplicar)
	oir(gui:GetPropertyChangedSignal("DisplayOrder"), function() board.DisplayOrder = gui.DisplayOrder - 2 end)
	oir(board:GetPropertyChangedSignal("AbsoluteSize"), marcar)
	oir(GuiService:GetPropertyChangedSignal("TopbarInset"), marcar)
	oir(UserInputService.InputBegan, function(input, procesado)
		if procesado or UserInputService:GetFocusedTextBox() then return end
		if menuDe and input.UserInputType == Enum.UserInputType.MouseButton1 then
			menuDe = nil                                  -- clic fuera: se cierra
			colocarMenu()
		end
		if input.KeyCode == Enum.KeyCode.Tab and juegoQuiere and gui.Enabled then
			abierta = not abierta                         -- misma tecla que la nativa
			if abierta then
				aplicar()
				if board.Enabled then _G.NXEntrada.entrar(board, -12, 0.3, { panel }) end
			else
				menuDe = nil
				_G.NXEntrada.cancelar(menu)
				_G.NXEntrada.salir(board, -12, { menu, panel }, function()
					menu.Visible = false
					aplicar()
				end)
			end
		end
	end)
	oir(Players.PlayerAdded, alta)
	oir(Players.PlayerRemoving, baja)
	local function vigilarEquipo(t)
		if not t:IsA("Team") then return end
		oir(t:GetPropertyChangedSignal("Name"), marcar)
		oir(t:GetPropertyChangedSignal("TeamColor"), marcar)
	end
	oir(Teams.ChildAdded, function(t) vigilarEquipo(t); marcar() end)
	oir(Teams.ChildRemoved, marcar)
	for _, t in ipairs(Teams:GetTeams()) do vigilarEquipo(t) end

	-- Cierre: misma señal que cleanupAll, pero con conexión propia para
	-- devolver la lista nativa pase lo que pase con el resto.
	oir(gui.AncestryChanged, function(_, padre)
		if padre or parado then return end
		parado = true
		soltar(conns)
		for _, rec in pairs(filas) do soltar(rec.conns); soltar(rec.stats) end
		board:Destroy()
		if juegoQuiere then pcall(function() StarterGui:SetCoreGuiEnabled(LISTA, true) end) end
	end)

	_G.NXCapa.montar(board)
	for _, plr in ipairs(Players:GetPlayers()) do alta(plr) end
	aplicar()
end)()

--[[ ==========================================================================
   Lista de Jugadores Moderna  v2.5   (pegada al Analyzer · misma ejecución)
   --------------------------------------------------------------------------
   Cambios en v2.5 (sobre v2.4):
   • TARJETAS REDISEÑADAS: más altas (82px), botones en fila HORIZONTAL
     debajo de la info (con AutomaticSize.X), texto de botón más grande
     (12pt), bordes sutiles con hover y stroke animados. Nombres de
     botones cortos ("Nombre", "Usuario", "Analizar") pa' que quepan
     en horizontal sin recorte.
   • ANIMACIONES: squish al arrastrar (igual que el Analyzer), bounce on
     release (Back Out 0.38s), open/close scale pop (0.92→1 al abrir,
     0.9+fade al cerrar), minimize/maximize con Back easing + micro pop,
     hover en tarjetas con stroke fade, press feedback en botones
     (squish 26→24px), copy animation con scale pop, focus/blur en la
     barra de búsqueda (stroke cambia a accent).
   --------------------------------------------------------------------------
   Cambios en v2.4 (sobre v2.3):
   • COLORES SINCRONIZADOS con el Analyzer. Si el Analyzer está cargado,
     la lista lee su tabla de tema VIVA (_G.NXTheme) y se cuelga de su
     repaint: cuando cambias el tema en Ajustes, la lista se repinta sola
     al instante. Si el Analyzer no está, usa la paleta Tor de respaldo.
   • BOTONES DE VENTANA estilo navegador, blindados: minimizar (–),
     pantalla completa / restaurar (cuadro dibujado con Frames pa' que
     NUNCA salga el cuadrito de glifo roto) y cerrar (X de verdad). Hit-area
     24x24, hover suave, borde sutil y consumen el input (no disparan el
     arrastre por accidente). Pantalla completa = ~96% de la pantalla.
   --------------------------------------------------------------------------
   Cambios en v2.3 (sobre v2.2): integración con el Analyzer (una sola
   ejecución) + BÚSQUEDA GLOBAL en todo Roblox (API users/search) con
   sección " Roblox" y botón "Analizar" (→ _G.NXAnalyze).
   Se mantiene TODO lo de v2.2: carga al instante, orden por secciones,
   sugerencias, arrastre y live update al entrar/salir jugadores.
============================================================================ ]]
-- IIFE (no `do...end`): una función propia tiene su PROPIO presupuesto de 200
-- locals de Luau. Con `do...end` los locals se apilaban sobre los ~154 del
-- Analyzer y reventaba ("Out of local registers ... exceeded limit 200").
;(function()
	-- ====================== SERVICIOS (reused from _G.NXServices) ======================
	local _S = _G.NXServices or {}
	local Players = _S.Players or game:GetService("Players")
	local UserInputService = _S.UserInputService or game:GetService("UserInputService")
	local TweenService = _S.TweenService or game:GetService("TweenService")
	local HttpService = _S.HttpService or game:GetService("HttpService")

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	-- ====================== TEMA (sincronizado con el Analyzer) ======================
	-- Si el Analyzer está cargado expone su tabla de colores VIVA (_G.NXTheme.C,
	-- se muta en sitio) + onRepaint. Nos colgamos de ahí: al cambiar el tema en
	-- Ajustes, prepaint() repinta toda la lista. Si no está, usamos FALLBACK.
	local NXT = rawget(_G, "NXTheme")
	local C = NXT and NXT.C or nil
	local WHITE = Color3.fromRGB(255, 255, 255)

	local FALLBACK = {
		bg=Color3.fromRGB(20,15,28), header=Color3.fromRGB(33,24,46), card=Color3.fromRGB(36,27,50),
		input=Color3.fromRGB(26,19,38), neutral=Color3.fromRGB(42,31,58), border=Color3.fromRGB(60,45,82),
		accent=Color3.fromRGB(160,100,210), accent2=Color3.fromRGB(122,82,178), onAccent=WHITE,
		text=Color3.fromRGB(238,233,246), subtext=Color3.fromRGB(158,143,176),
		good=Color3.fromRGB(80,190,110), bad=Color3.fromRGB(196,78,92),
		avatarBg=Color3.fromRGB(52,40,72), scrollbar=Color3.fromRGB(108,86,140),
		globe=Color3.fromRGB(160,100,210),
	}

	local function lighten(c, k) return Color3.new(math.min(c.R+k,1), math.min(c.G+k,1), math.min(c.B+k,1)) end
	local function darken(c, k) return Color3.new(c.R*k, c.G*k, c.B*k) end

	-- Resuelve un "rol" de color al Color3 actual (tema vivo del Analyzer o
	-- respaldo). Los roles propios de la lista se derivan del tema del Analyzer.
	local function col(role)
		if role == "white" then return WHITE end
		if C then
			local direct = C[role]
			if direct ~= nil then return direct end
			if role == "header"    then return C.surface end
			if role == "avatarBg"  then return C.surface end
			if role == "scrollbar" then return C.accent end
			if role == "globe"     then return C.accent end
			if role == "accent2"   then return darken(C.accent, 0.78) end
		end
		return FALLBACK[role] or FALLBACK.accent
	end

	-- Registro de temizado: (inst, prop, rol). prepaint() lo recorre al cambiar
	-- el tema. El slot pasa a nil cuando la instancia se destruye (sin leaks).
	local plRoleMap = {}
	local plLimite = 512   -- al superarlo se descartan las entradas ya destruidas
	local vivo = true
	local function pthemed(inst, prop, role)
		local entry = { inst = inst, prop = prop, role = role }
		table.insert(plRoleMap, entry)
		pcall(function() inst.Destroying:Connect(function() entry.inst = nil end) end)
		pcall(function() inst[prop] = col(role) end)
		if #plRoleMap > plLimite then
			local n, total = 0, #plRoleMap
			for i = 1, total do
				local e = plRoleMap[i]
				if e.inst then n = n + 1; plRoleMap[n] = e end
			end
			for i = total, n + 1, -1 do plRoleMap[i] = nil end
			plLimite = math.max(512, n * 2)
		end
		return inst
	end
	local prepaintExtra = {}
	local function onPrepaint(fn)
		table.insert(prepaintExtra, fn)
		-- El llamador puede liberar su callback cuando destruya el componente
		-- propietario. Esto evita que jugadores que ya salieron dejen closures
		-- permanentes en cada cambio de tema.
		return function()
			for i = #prepaintExtra, 1, -1 do
				if prepaintExtra[i] == fn then table.remove(prepaintExtra, i) end
			end
		end
	end
	local function prepaint()
		if not vivo then return end
		local n = 0
		for i = 1, #plRoleMap do
			local e = plRoleMap[i]
			if e.inst then
				n = n + 1
				plRoleMap[n] = e
				pcall(function() e.inst[e.prop] = col(e.role) end)
			end
		end
		for i = #plRoleMap, n + 1, -1 do plRoleMap[i] = nil end
		for _, fn in ipairs(prepaintExtra) do pcall(fn) end
	end
	if NXT and NXT.onRepaint then pcall(NXT.onRepaint, prepaint) end

	-- Proxy de compatibilidad: TOR.x devuelve el color VIVO del rol "x".
	local TOR = setmetatable({}, { __index = function(_, k) return col(k) end })

	-- ====================== PORTAPAPELES ======================
	local function copiar(texto)
		local fns = { (getgenv and getgenv().setclipboard), setclipboard, (syn and syn.write_clipboard), toclipboard }
		for _, fn in ipairs(fns) do
			if type(fn) == "function" then
				local ok = pcall(fn, texto)
				if ok then return true end
			end
		end
		warn("[Lista] No se encontró una función de portapapeles disponible.")
		return false
	end

	-- ====================== HTTP (pa' la búsqueda global en TODO Roblox) ======================
	local httpRequest = (syn and syn.request) or http_request or request or (http and http.request)

	-- POST JSON (pa' resolver el username EXACTO). El endpoint usernames/users es
	-- de lectura y NO necesita CSRF/sesión → encuentra nombres exactos que el
	-- buscador difuso (users/search) a veces no devuelve.
	-- Reusa el apiPost global (directo primero, proxy solo de respaldo, JSON con pcall).
	local _sharedApiPost = apiPost
	local function apiPost(url, bodyTbl)
		local data = _sharedApiPost(url, bodyTbl)
		return data
	end

	-- ====================== LIMPIAR GUI ANTERIOR ======================
	_G.NXCapa.limpiar("ListaJugadoresModerna")

	local gui = Instance.new("ScreenGui")
	gui.Name = "ListaJugadoresModerna"
	gui.AutoLocalize = false
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- Por encima de la UI del juego, pero UNO por debajo del Analyzer, para que
	-- al solaparse mande siempre la ventana principal.
	gui.DisplayOrder = _G.NXCapa.TOPE - 1
	_G.NXCapa.montar(gui)

	local listaConns = {}
	-- Misma limpieza que track(): descarta las ya desconectadas al crecer.
	local function ltrack(conn)
		table.insert(listaConns, conn)
		if #listaConns > (listaConns.lim or 256) then
			local n, total = 0, #listaConns
			for i = 1, total do
				local c = listaConns[i]
				local ok, viva = pcall(function() return c.Connected end)
				if not (ok and viva == false) then n = n + 1; listaConns[n] = c end
			end
			for i = total, n + 1, -1 do listaConns[i] = nil end
			listaConns.lim = math.max(256, n * 2)
		end
		return conn
	end

	local cardGlowGrads = {}
	ltrack(game:GetService("RunService").Heartbeat:Connect(function(dt)
		if not gui.Enabled or store.animations == false then return end
		for i = #cardGlowGrads, 1, -1 do
			local g = cardGlowGrads[i]
			if g and g.Parent then
				if g.Parent.Transparency < 1 then         -- borde invisible: no se gira
					g.Rotation = (g.Rotation + dt * 20) % 360
				end
			else
				table.remove(cardGlowGrads, i)
			end
		end
	end))
	gui.AncestryChanged:Connect(function(_, newP)
		if not newP then
			vivo = false
			for _, c in ipairs(listaConns) do pcall(function() c:Disconnect() end) end
			table.clear(listaConns)
			table.clear(plRoleMap)
			table.clear(prepaintExtra)
		end
	end)

	-- ====================== VENTANA PRINCIPAL ======================
	local ANCHO, ALTO = 400, 520
	local ventana = Instance.new("Frame")
	ventana.Name = "Ventana"
	ventana.Size = UDim2.new(0, ANCHO, 0, ALTO)
	-- Posición inicial = FALLBACK (se aplica si el Analyzer no está cargado).
	-- El docking real (anclar a la derecha del Analyzer con un gap) se hace al
	-- final del init en task.defer → ver "DOCKING" más abajo.
	ventana.Position = UDim2.new(0.5, 338, 0.5, -ALTO/2)
	ventana.BorderSizePixel = 0
	ventana.Active = true
	ventana.ClipsDescendants = true
	if _G.NXEntrada then _G.NXEntrada.esconder(2, 16, ventana) end
	ventana.Parent = gui
	pthemed(ventana, "BackgroundColor3", "bg")
	Instance.new("UICorner", ventana).CornerRadius = UDim.new(0, 12)
	do
		local lbg

		local function applyGlow()
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()

			if isGlow then
				ventana.BackgroundTransparency = _G.NXDS.VIDRIO.lista / 0.4
				if not lbg then
					lbg = Instance.new("ImageLabel")
					lbg.Name = "ArcticBgLista"
					lbg.Size = UDim2.fromScale(1, 1)
					lbg.BackgroundTransparency = 1
					lbg.ImageTransparency = 0.4
					lbg.ScaleType = Enum.ScaleType.Crop
					lbg.ZIndex = 0
					lbg.Parent = ventana
					Instance.new("UICorner", lbg).CornerRadius = UDim.new(0, 12)
					task.spawn(function()
						local iconKey = (_G.NXTheme and _G.NXTheme.glowBgMap and _G.NXTheme.glowBgMap[store.theme]) or "arctic_bg"
						if not _G.NXEsperaIcono(iconKey, lbg) then return end
						if lbg and lbg.Parent then
							lbg.Image = _G.NXIcons[iconKey]
						end
					end)
				end
				lbg.Visible = true
				local iconKey = (_G.NXTheme and _G.NXTheme.glowBgMap and _G.NXTheme.glowBgMap[store.theme]) or "arctic_bg"
				if _G.NXIcons and _G.NXIcons[iconKey] and _G.NXIcons[iconKey] ~= "" then
					lbg.Image = _G.NXIcons[iconKey]
				end
			else
				ventana.BackgroundTransparency = _G.NXDS.VIDRIO.lista
				if lbg then
					lbg.Visible = false
				end
			end
		end

		applyGlow()
		onPrepaint(applyGlow)
		_G.NXDS.vidrio(ventana, 12)
	end

	local borde = Instance.new("UIStroke", ventana)
	borde.Thickness = 1
	borde.Transparency = 0.3
	pthemed(borde, "Color", "border")
	onPrepaint(function()
		local nxt = _G.NXTheme
		local isGlow = nxt and nxt.isGlow and nxt.isGlow()
		borde.Transparency = isGlow and 0.08 or 0.3
		borde.Thickness = isGlow and 2.0 or 1
	end)

	-- ====================== ENCABEZADO ======================
	local encabezado = Instance.new("Frame", ventana)
	encabezado.Name = "Encabezado"
	encabezado.Size = UDim2.new(1, 0, 0, 38)
	encabezado.BorderSizePixel = 0
	encabezado.BackgroundTransparency = 1
	Instance.new("UICorner", encabezado).CornerRadius = UDim.new(0, 12)

	local titulo = Instance.new("TextLabel", encabezado)
	titulo.Size = UDim2.new(1, -110, 1, 0)
	titulo.Position = UDim2.new(0, 14, 0, 0)
	titulo.BackgroundTransparency = 1
	titulo.Font = Enum.Font.GothamBold
	titulo.Text = "Jugadores: 0"
	titulo.TextSize = 15
	titulo.TextXAlignment = Enum.TextXAlignment.Left
	titulo.TextTruncate = Enum.TextTruncate.AtEnd
	pthemed(titulo, "TextColor3", "accent")

	-- ====================== CONTROLES DE VENTANA (estilo navegador, blindados) ======================
	-- Contenedor anclado a la derecha; 3 botones en fila: minimizar, pantalla
	-- completa, cerrar. Iconos DIBUJADOS con Frames (no glifos) pa' que jamás
	-- salga el "tofu"/cuadrito; la X de cerrar sí es letra (siempre renderiza).
	-- Son TextButton → consumen el clic y no arrancan el arrastre.
	local controles = Instance.new("Frame", encabezado)
	controles.Name = "Controles"
	controles.AnchorPoint = Vector2.new(1, 0.5)
	controles.Position = UDim2.new(1, -8, 0.5, 0)
	controles.Size = UDim2.new(0, 24*2 + 6, 0, 24)
	controles.BackgroundTransparency = 1
	local layoutCtrl = Instance.new("UIListLayout", controles)
	layoutCtrl.FillDirection = Enum.FillDirection.Horizontal
	layoutCtrl.Padding = UDim.new(0, 6)
	layoutCtrl.SortOrder = Enum.SortOrder.LayoutOrder
	layoutCtrl.VerticalAlignment = Enum.VerticalAlignment.Center

	local function crearControl(orden, baseRole, onClick, noBubble)
		local b = Instance.new("TextButton", controles)
		b.Size = UDim2.new(0, 24, 0, 24)
		b.LayoutOrder = orden
		b.AutoButtonColor = false
		b.Text = ""
		b.BorderSizePixel = 0
		b.Active = true
		b:SetAttribute("rolBase", baseRole)
		Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
		if noBubble then
			b.BackgroundTransparency = 1
		else
			pthemed(b, "BackgroundColor3", baseRole)
			local st = Instance.new("UIStroke", b)
			st.Thickness = 1
			st.Transparency = 0.35
			pthemed(st, "Color", "border")
		end
		if not noBubble then
			b.MouseEnter:Connect(function()
				TweenService:Create(b, TweenInfo.new(0.12), { BackgroundColor3 = lighten(col(baseRole), 0.10) }):Play()
			end)
			b.MouseLeave:Connect(function()
				TweenService:Create(b, TweenInfo.new(0.16), { BackgroundColor3 = col(baseRole) }):Play()
			end)
		end
		_G.NXDS.press(b)
		b.MouseButton1Click:Connect(onClick)
		return b
	end

	local minimizado = false
	local NORMAL_SIZE = UDim2.new(0, ANCHO, 0, ALTO)
	local posGuardada = ventana.Position
	local _ventanaTween = nil
	local function aplicarVentana(animar)
		local size = NORMAL_SIZE
		if minimizado then
			size = UDim2.new(size.X.Scale, size.X.Offset, 0, 38)
		end
		local dur = animar == false and 0 or 0.3
		local info = TweenInfo.new(dur, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		if _ventanaTween then pcall(function() _ventanaTween:Cancel() end) end
		-- Solo animar Size — la posición la controlan el arrastre y dockNextToAnalyzer
		_ventanaTween = TweenService:Create(ventana, info, { Size = size })
		_ventanaTween:Play()
	end

	-- (1) Minimizar: barra horizontal dibujada.
	local minBtn = crearControl(1, "neutral", function()
		minimizado = not minimizado
		aplicarVentana(true)
	end, true)
	do
		local bar = Instance.new("Frame", minBtn)
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.new(0.5, 0, 0.5, 0)
		bar.Size = UDim2.new(0, 11, 0, 2)
		bar.BorderSizePixel = 0
		Instance.new("UICorner", bar).CornerRadius = UDim.new(1, 0)
		pthemed(bar, "BackgroundColor3", "text")
	end

	-- (2) Cerrar: X dibujada con dos Frames rotados, blanca sobre rojo.
	local cerrarBtn = crearControl(2, "bad", function()
		vivo = false
		_G.NXEntrada.salir(gui, 16, { ventana }, function() gui:Destroy() end)
	end)
	do
		local closeIco = Instance.new("ImageLabel", cerrarBtn)
		closeIco.Size = UDim2.fromOffset(20, 20)
		closeIco.AnchorPoint = Vector2.new(0.5, 0.5)
		closeIco.Position = UDim2.new(0.5, 0, 0.5, 0)
		closeIco.BackgroundTransparency = 1
		closeIco.Image = (_G.NXIcons and _G.NXIcons.close and _G.NXIcons.close ~= "" and _G.NXIcons.close) or ""
		closeIco.ImageColor3 = Color3.fromRGB(255, 255, 255)
		closeIco.ScaleType = Enum.ScaleType.Fit
		closeIco.ZIndex = cerrarBtn.ZIndex + 1
		if closeIco.Image == "" then
			task.spawn(function()
				local tries = 0
				while not (_G.NXIcons and _G.NXIcons.close and _G.NXIcons.close ~= "") do
					tries = tries + 1
					if tries > 50 then return end
					task.wait(0.1)
				end
				if closeIco and closeIco.Parent then
					closeIco.Image = _G.NXIcons.close
				end
			end)
		end
	end
	cerrarBtn.BackgroundTransparency = 1
	cerrarBtn:FindFirstChildOfClass("UIStroke"):Destroy()
	do
		local cIco = cerrarBtn:FindFirstChildOfClass("ImageLabel")
		cerrarBtn.MouseEnter:Connect(function()
			TweenService:Create(cIco, TweenInfo.new(0.12), { ImageColor3 = Color3.fromRGB(255, 80, 80) }):Play()
		end)
		cerrarBtn.MouseLeave:Connect(function()
			TweenService:Create(cIco, TweenInfo.new(0.16), { ImageColor3 = Color3.fromRGB(255, 255, 255) }):Play()
		end)
	end

	-- ====================== BÚSQUEDA EXPANDABLE ======================
	local cajaBusqueda
	do
		local SEARCH_COLLAPSED_W = 36
		local SEARCH_EXPANDED_W_SCALE = 1
		local SEARCH_EXPANDED_W_OFFSET = -20

		local searchContainer = Instance.new("Frame", ventana)
		searchContainer.Name = "SearchContainer"
		searchContainer.Size = UDim2.fromOffset(SEARCH_COLLAPSED_W, 34)
		searchContainer.Position = UDim2.new(0, 8, 0, 44)
		searchContainer.BackgroundColor3 = col("input")
		searchContainer.BorderSizePixel = 0
		searchContainer.ClipsDescendants = true
		Instance.new("UICorner", searchContainer).CornerRadius = UDim.new(0, 12)
		pthemed(searchContainer, "BackgroundColor3", "input")

		local cajaStroke = Instance.new("UIStroke", searchContainer)
		cajaStroke.Thickness = 1
		cajaStroke.Transparency = 0.7
		cajaStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		pthemed(cajaStroke, "Color", "border")

		local lupaBtn = Instance.new("ImageButton", searchContainer)
		lupaBtn.Name = "LupaBtn"
		lupaBtn.Size = UDim2.fromOffset(18, 18)
		lupaBtn.Position = UDim2.new(0, 10, 0.5, -9)
		lupaBtn.BackgroundTransparency = 1
		lupaBtn.ImageColor3 = col("subtext")
		lupaBtn.AutoButtonColor = false
		lupaBtn.Image = (_G.NXSearchIcon ~= "") and _G.NXSearchIcon or "rbxassetid://6031154871"
		lupaBtn.ScaleType = Enum.ScaleType.Fit
		pthemed(lupaBtn, "ImageColor3", "subtext")
		task.spawn(function()
			local tries = 0
			while not (_G.NXSearchIcon and _G.NXSearchIcon ~= "") do
				tries = tries + 1
				if tries > 50 then return end
				task.wait(0.2)
			end
			if lupaBtn and lupaBtn.Parent then lupaBtn.Image = _G.NXSearchIcon end
		end)

		cajaBusqueda = Instance.new("TextBox", searchContainer)
		cajaBusqueda.Name = "CajaBusqueda"
		cajaBusqueda.Size = UDim2.new(1, -76, 1, 0)
		cajaBusqueda.Position = UDim2.new(0, 38, 0, 0)
		cajaBusqueda.PlaceholderText = "Buscar en el servidor o en todo Roblox"
		cajaBusqueda.Font = Enum.Font.Gotham
		cajaBusqueda.TextSize = 13
		cajaBusqueda.BackgroundTransparency = 1
		cajaBusqueda.BorderSizePixel = 0
		cajaBusqueda.ClearTextOnFocus = false
		cajaBusqueda.Text = ""
		cajaBusqueda.TextXAlignment = Enum.TextXAlignment.Left
		cajaBusqueda.TextTransparency = 1
		cajaBusqueda.ClipsDescendants = true
		cajaBusqueda.Active = false
		cajaBusqueda.Interactable = false
		pthemed(cajaBusqueda, "TextColor3", "text")
		pthemed(cajaBusqueda, "PlaceholderColor3", "subtext")
		local padBusqueda = Instance.new("UIPadding", cajaBusqueda)
		padBusqueda.PaddingRight = UDim.new(0, 8)

		local closeBtn = Instance.new("ImageButton", searchContainer)
		closeBtn.Name = "SearchCloseBtn"
		closeBtn.Size = UDim2.fromOffset(24, 24)
		closeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		closeBtn.Position = UDim2.new(1, -22, 0.5, 0)
		closeBtn.BackgroundTransparency = 1
		closeBtn.AutoButtonColor = false
		closeBtn.ImageTransparency = 1
		closeBtn.Visible = false
		closeBtn.ZIndex = searchContainer.ZIndex + 2
		closeBtn.ScaleType = Enum.ScaleType.Fit
		if _G.NXIcons and _G.NXIcons.close and _G.NXIcons.close ~= "" then
			closeBtn.Image = _G.NXIcons.close
		else
			closeBtn.Image = "rbxassetid://6031094678"
			task.spawn(function()
				local tries = 0
				while not (_G.NXIcons and _G.NXIcons.close and _G.NXIcons.close ~= "") do
					tries = tries + 1
					if tries > 50 then return end
					task.wait(0.1)
				end
				if closeBtn and closeBtn.Parent then
					closeBtn.Image = _G.NXIcons.close
				end
			end)
		end
		closeBtn.ImageColor3 = col("subtext")
		pthemed(closeBtn, "ImageColor3", "subtext")

		ltrack(closeBtn.MouseEnter:Connect(function()
			TweenService:Create(closeBtn, TweenInfo.new(0.15, Enum.EasingStyle.Quint), {
				ImageColor3 = col("text")
			}):Play()
		end))
		ltrack(closeBtn.MouseLeave:Connect(function()
			TweenService:Create(closeBtn, TweenInfo.new(0.2, Enum.EasingStyle.Quint), {
				ImageColor3 = col("subtext")
			}):Play()
		end))

		local expanded = false
		local expandTw, collapseTw, textTw

		local function expandSearch()
			if expanded then return end
			expanded = true
			if collapseTw then pcall(function() collapseTw:Cancel() end) end
			local info = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
			expandTw = TweenService:Create(searchContainer, info, {
				Size = UDim2.new(SEARCH_EXPANDED_W_SCALE, SEARCH_EXPANDED_W_OFFSET, 0, 34)
			})
			expandTw:Play()
			cajaBusqueda.Active = true
			cajaBusqueda.Interactable = true
			textTw = TweenService:Create(cajaBusqueda, info, { TextTransparency = 0 })
			textTw:Play()
			TweenService:Create(cajaStroke, info, { Transparency = 0.1, Color = col("accent"), Thickness = 1.5 }):Play()
			TweenService:Create(lupaBtn, info, { ImageColor3 = col("accent") }):Play()
			closeBtn.Visible = true
			TweenService:Create(closeBtn, info, { ImageTransparency = 0 }):Play()
			task.delay(0.32, function()
				if expanded and cajaBusqueda and cajaBusqueda.Parent then
					cajaBusqueda:CaptureFocus()
				end
			end)
		end

		local function collapseSearch(force)
			if not expanded then return end
			if not force and cajaBusqueda.Text ~= "" then return end
			if force then cajaBusqueda.Text = "" end
			expanded = false
			cajaBusqueda.Active = false
			cajaBusqueda.Interactable = false
			if expandTw then pcall(function() expandTw:Cancel() end) end
			local info = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
			collapseTw = TweenService:Create(searchContainer, info, {
				Size = UDim2.fromOffset(SEARCH_COLLAPSED_W, 34)
			})
			collapseTw:Play()
			textTw = TweenService:Create(cajaBusqueda, info, { TextTransparency = 1 })
			textTw:Play()
			TweenService:Create(cajaStroke, info, { Transparency = 0.7, Color = col("border"), Thickness = 1 }):Play()
			TweenService:Create(lupaBtn, info, { ImageColor3 = col("subtext") }):Play()
			TweenService:Create(closeBtn, info, { ImageTransparency = 1 }):Play()
			task.delay(0.25, function()
				if not expanded then closeBtn.Visible = false end
			end)
		end

		_G.NXDS.press(closeBtn)
		ltrack(closeBtn.MouseButton1Click:Connect(function()
			cajaBusqueda:ReleaseFocus()
			collapseSearch(true)
		end))

		_G.NXDS.press(lupaBtn)
		ltrack(lupaBtn.MouseButton1Click:Connect(function()
			if not expanded then
				expandSearch()
			else
				cajaBusqueda:CaptureFocus()
			end
		end))

		ltrack(searchContainer.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				if not expanded then
					expandSearch()
				end
			end
		end))

		ltrack(cajaBusqueda.FocusLost:Connect(function(enterPressed)
			if not enterPressed then
				task.delay(0.2, function()
					if cajaBusqueda.Text == "" then
						collapseSearch()
					end
				end)
			end
		end))

		ltrack(UserInputService.InputBegan:Connect(function(input, gpe)
			if gpe then return end
			if input.KeyCode == Enum.KeyCode.Escape and expanded then
				cajaBusqueda:ReleaseFocus()
				collapseSearch(true)
			end
		end))

		ltrack(searchContainer.MouseEnter:Connect(function()
			if expanded then return end
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			TweenService:Create(cajaStroke, TweenInfo.new(0.2, Enum.EasingStyle.Quint), {
				Transparency = isGlow and 0.15 or 0.4, Color = col("accent")
			}):Play()
			TweenService:Create(lupaBtn, TweenInfo.new(0.2, Enum.EasingStyle.Quint), {
				ImageColor3 = col("accent")
			}):Play()
		end))
		ltrack(searchContainer.MouseLeave:Connect(function()
			if expanded then return end
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			TweenService:Create(cajaStroke, TweenInfo.new(0.25, Enum.EasingStyle.Quint), {
				Transparency = isGlow and 0.35 or 0.7, Color = isGlow and col("accent") or col("border")
			}):Play()
			if not isGlow then
				TweenService:Create(lupaBtn, TweenInfo.new(0.25, Enum.EasingStyle.Quint), {
					ImageColor3 = col("subtext")
				}):Play()
			end
		end))

		local searchGrad = Instance.new("UIGradient", searchContainer)
		searchGrad.Rotation = 90

		do
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			searchContainer.BackgroundTransparency = isGlow and 0.40 or 0
		end
		onPrepaint(function()
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			searchContainer.BackgroundTransparency = isGlow and 0.40 or 0
			if isGlow then
				searchGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
					ColorSequenceKeypoint.new(1, col("input")),
				})
				searchGrad.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.92),
					NumberSequenceKeypoint.new(0.5, 0.96),
					NumberSequenceKeypoint.new(1, 1),
				})
				if expanded then
					cajaStroke.Transparency = 0.1
					cajaStroke.Color = col("accent")
					cajaStroke.Thickness = 1.5
				else
					cajaStroke.Color = col("accent")
					cajaStroke.Transparency = 0.35
					cajaStroke.Thickness = 1.5
					lupaBtn.ImageColor3 = col("accent")
				end
			else
				searchGrad.Transparency = NumberSequence.new(1)
				if not expanded then
					cajaStroke.Transparency = 0.7
					cajaStroke.Color = col("border")
					cajaStroke.Thickness = 1
					lupaBtn.ImageColor3 = col("subtext")
				end
			end
		end)
	end

	local function onSearchBlur() end

	-- ====================== PANEL DE SUGERENCIAS ======================
	local panelSugerencias = Instance.new("Frame", ventana)
	panelSugerencias.Size = UDim2.new(1, -16, 0, 0)
	panelSugerencias.Position = UDim2.new(0, 8, 0, 84)
	panelSugerencias.BorderSizePixel = 0
	panelSugerencias.Visible = false
	panelSugerencias.ZIndex = 5
	panelSugerencias.ClipsDescendants = true
	pthemed(panelSugerencias, "BackgroundColor3", "card")
	Instance.new("UICorner", panelSugerencias).CornerRadius = UDim.new(0, 8)

	local strokeSug = Instance.new("UIStroke", panelSugerencias)
	strokeSug.Thickness = 1
	strokeSug.Transparency = 0.4
	pthemed(strokeSug, "Color", "border")

	local listaSugerencias = Instance.new("UIListLayout", panelSugerencias)
	listaSugerencias.SortOrder = Enum.SortOrder.LayoutOrder
	listaSugerencias.Padding = UDim.new(0, 0)

	-- ====================== ÁREA DE TARJETAS ======================
	local scroll = Instance.new("ScrollingFrame", ventana)
	scroll.Size = UDim2.new(1, -8, 1, -90)
	scroll.Position = UDim2.new(0, 4, 0, 86)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	pthemed(scroll, "BackgroundColor3", "input")
	pthemed(scroll, "ScrollBarImageColor3", "accent")

	local layoutLista = Instance.new("UIListLayout", scroll)
	layoutLista.Padding = UDim.new(0, 4)
	layoutLista.FillDirection = Enum.FillDirection.Vertical
	layoutLista.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layoutLista.SortOrder = Enum.SortOrder.LayoutOrder

	local paddingLista = Instance.new("UIPadding", scroll)
	paddingLista.PaddingTop = UDim.new(0, 4)
	paddingLista.PaddingBottom = UDim.new(0, 4)

	do
		local sTarget = 0
		local sCurrent = 0
		local sMoving = false
		local SMOOTH = 0.0004
		local STEP = 50

		local sConn
		local function startSmooth()
			if sConn then return end
			sConn = ltrack(game:GetService("RunService").RenderStepped:Connect(function(dt)
				if not scroll or not scroll.Parent then sConn:Disconnect(); sConn = nil return end
				local maxY = math.max(0, scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteSize.Y)
				sTarget = math.clamp(sTarget, 0, maxY)
				local alpha = 1 - SMOOTH ^ dt
				sCurrent = sCurrent + (sTarget - sCurrent) * alpha
				if math.abs(sTarget - sCurrent) < 0.5 then
					sCurrent = sTarget
					scroll.CanvasPosition = Vector2.new(0, sCurrent)
					sConn:Disconnect(); sConn = nil
					return
				end
				scroll.CanvasPosition = Vector2.new(0, sCurrent)
			end))
		end
		ltrack({ Disconnect = function() if sConn then sConn:Disconnect(); sConn = nil end end })

		ltrack(scroll.InputChanged:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseWheel then
				if not sConn then sCurrent = scroll.CanvasPosition.Y; sTarget = sCurrent end
				local maxY = math.max(0, scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteSize.Y)
				sTarget = math.clamp(sTarget - input.Position.Z * STEP, 0, maxY)
				startSmooth()
			end
		end))

		scroll.ScrollingEnabled = false
	end

	local sinResultados = Instance.new("TextLabel", ventana)
	sinResultados.Size = UDim2.new(1, -20, 0, 30)
	sinResultados.Position = UDim2.new(0, 10, 0.5, -15)
	sinResultados.BackgroundTransparency = 1
	sinResultados.Font = Enum.Font.Gotham
	sinResultados.TextSize = 13
	sinResultados.Text = "No se encontraron jugadores"
	sinResultados.Visible = false
	pthemed(sinResultados, "TextColor3", "subtext")

	-- ====================== ESTADO ======================
	local tarjetas = {}       -- [Player] = { frame, userId, username, displayName, ... }
	local hayVisiblesLocal = false
	local numGlobales = 0     -- cuántos resultados globales hay pintados ahora
	local globalActivo = false -- true cuando hay sección " Roblox" en pantalla
	                           -- (declarado arriba a propósito: lo capturan
	                           --  actualizarSinResultados, crear/limpiarGlobales)

	-- ====================== ORDENAMIENTO Y SECCIONES ======================
	local function obtenerCategoriaYClave(displayName)
		if displayName == "" then return 2, "" end
		local primerCaracter = displayName:sub(1,1)
		local byte = primerCaracter:byte()
		if not byte then return 3, displayName:lower() end

		if byte >= 48 and byte <= 57 then
			return 0, displayName:lower()
		elseif (byte >= 65 and byte <= 90) or (byte >= 97 and byte <= 122) then
			return 1, displayName:lower()
		elseif byte >= 32 and byte <= 126 then
			return 2, displayName:lower()
		else
			return 3, displayName:lower()
		end
	end

	local function obtenerSeccion(displayName)
		local primerCaracter = displayName:sub(1,1)
		local byte = primerCaracter:byte()
		if not byte then return "Other" end
		if byte >= 48 and byte <= 57 then
			return "0-9"
		elseif (byte >= 65 and byte <= 90) or (byte >= 97 and byte <= 122) then
			return string.upper(primerCaracter)
		elseif byte >= 32 and byte <= 126 then
			return "#"
		else
			return "Other"
		end
	end

	local function compararJugadores(plr1, plr2)
		local datos1 = tarjetas[plr1]
		local datos2 = tarjetas[plr2]
		if not datos1 or not datos2 then return false end
		local cat1, clave1 = obtenerCategoriaYClave(datos1.displayName)
		local cat2, clave2 = obtenerCategoriaYClave(datos2.displayName)
		if cat1 ~= cat2 then return cat1 < cat2 end
		return clave1 < clave2
	end

	-- ====================== ANIMACIÓN DE BOTÓN COPIADO ======================
	local function animarCopiado(btn, textoOriginal)
		btn.Text = "Copiado"
		TweenService:Create(btn, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundColor3 = col("good") }):Play()
		-- pop scale
		local sc = btn:FindFirstChild("CopyScale")
		if not sc then sc = Instance.new("UIScale", btn); sc.Name = "CopyScale" end
		sc.Scale = 1.12
		TweenService:Create(sc, TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), { Scale = 1 }):Play()
		task.delay(1.0, function()
			if btn and btn.Parent then
				btn.Text = textoOriginal
				local role = btn:GetAttribute("rolBase") or "accent"
				TweenService:Create(btn, TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundColor3 = col(role) }):Play()
			end
		end)
	end

	-- Botón estándar de tarjeta (color por ROL → sincronizado con el tema).
	local function crearBotonTarjeta(parent, texto, orden, role, accion)
		local btn = Instance.new("TextButton", parent)
		btn.Size = UDim2.new(1, 0, 0, 28)
		btn.LayoutOrder = orden
		btn.Text = texto
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.TextTruncate = Enum.TextTruncate.AtEnd
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn:SetAttribute("rolBase", role)
		Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)
		pthemed(btn, "BackgroundColor3", role)
		pthemed(btn, "TextColor3", "onAccent")
		local btnStroke = Instance.new("UIStroke", btn)
		btnStroke.Thickness = 1; btnStroke.Transparency = 0.7
		btnStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		pthemed(btnStroke, "Color", "border")
		do
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			if isGlow then
				btn.BackgroundTransparency = 0.35
				local btnGrad = Instance.new("UIGradient", btn)
				btnGrad.Rotation = 135
				btnGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 255, 255)),
					ColorSequenceKeypoint.new(0.35, Color3.fromRGB(220, 220, 230)),
					ColorSequenceKeypoint.new(0.7, col(role)),
					ColorSequenceKeypoint.new(1.0, col(role)),
				})
				btnGrad.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.50),
					NumberSequenceKeypoint.new(0.25, 0.70),
					NumberSequenceKeypoint.new(0.6, 0.88),
					NumberSequenceKeypoint.new(1.0, 0.95),
				})
				btnStroke.Thickness = 1.2
				btnStroke.Transparency = 0.20
				btnStroke.Color = Color3.fromRGB(255, 255, 255)
				local bsGrad = Instance.new("UIGradient", btnStroke)
				bsGrad.Rotation = 135
				bsGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0.0, Color3.fromRGB(255, 255, 255)),
					ColorSequenceKeypoint.new(0.4, Color3.fromRGB(200, 200, 215)),
					ColorSequenceKeypoint.new(1.0, Color3.fromRGB(80, 80, 100)),
				})
				bsGrad.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0.0, 0.10),
					NumberSequenceKeypoint.new(0.4, 0.40),
					NumberSequenceKeypoint.new(1.0, 0.75),
				})
			end
		end
		btn.MouseEnter:Connect(function()
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			if isGlow then
				TweenService:Create(btn, _G.NXDS.motion.fast, { BackgroundTransparency = 0.20 }):Play()
			else
				TweenService:Create(btn, _G.NXDS.motion.fast, { BackgroundColor3 = lighten(col(role), 0.10) }):Play()
			end
			TweenService:Create(btnStroke, TweenInfo.new(0.12), { Transparency = 0.1 }):Play()
		end)
		btn.MouseLeave:Connect(function()
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			if isGlow then
				TweenService:Create(btn, _G.NXDS.motion.base, { BackgroundTransparency = 0.35 }):Play()
			else
				TweenService:Create(btn, _G.NXDS.motion.base, { BackgroundColor3 = col(role) }):Play()
			end
			TweenService:Create(btnStroke, TweenInfo.new(0.18), { Transparency = isGlow and 0.20 or 0.7 }):Play()
		end)
		_G.NXDS.press(btn)
		btn.MouseButton1Click:Connect(function() accion(btn, texto) end)
		return btn
	end

	-- Llama al Analyzer (si está cargado) pa' analizar a esa persona.
	local function analizarEnAnalyzer(usernameOId)
		if type(_G.NXAnalyze) == "function" then
			pcall(_G.NXAnalyze, usernameOId, "lista")
			return true
		end
		warn("[Lista] El Analyzer no está cargado (sin _G.NXAnalyze).")
		return false
	end

	-- forward declare
	local actualizarSinResultados

	-- ====================== ACTUALIZACIÓN COMPLETA DE LA LISTA (servidor) ======================
	local function actualizarLista()
		local jugadores = {}
		for plr, _ in pairs(tarjetas) do table.insert(jugadores, plr) end
		table.sort(jugadores, compararJugadores)

		local texto = cajaBusqueda.Text:lower()
		local hayFiltro = (texto ~= "")
		local jugadoresVisibles = {}
		for _, plr in ipairs(jugadores) do
			local datos = tarjetas[plr]
			if not hayFiltro
				or string.find(datos.username:lower(), texto, 1, true)
				or string.find(datos.displayName:lower(), texto, 1, true) then
				table.insert(jugadoresVisibles, plr)
			end
		end

		-- Limpiar SOLO las secciones locales (no tocar las globales)
		for _, hijo in ipairs(scroll:GetChildren()) do
			if hijo:IsA("Frame") and hijo.Name:find("^Seccion_") then
				hijo:Destroy()
			end
		end

		for plr, datos in pairs(tarjetas) do
			datos.frame.Visible = false
			datos.frame.LayoutOrder = 9999
		end

		local orden = 1
		local ultimaSeccion = nil
		for _, plr in ipairs(jugadoresVisibles) do
			local datos = tarjetas[plr]
			-- Al BUSCAR, agrupamos a los del servidor bajo un único header claro
			-- ("En este servidor"), bien dividido del bloque global " Roblox".
			-- Sin filtro, se mantienen las secciones alfabéticas de siempre.
			local seccion = hayFiltro and "En este servidor" or obtenerSeccion(datos.displayName)
			if seccion ~= ultimaSeccion then
				local header = Instance.new("Frame", scroll)
				header.Name = "Seccion_" .. seccion
				header.Size = UDim2.new(1, -16, 0, 24)
				header.BorderSizePixel = 0
				header.LayoutOrder = orden
				pthemed(header, "BackgroundColor3", "header")
				Instance.new("UICorner", header).CornerRadius = UDim.new(0, 8)

				local label = Instance.new("TextLabel", header)
				label.Size = UDim2.new(1, -16, 1, 0)
				label.Position = UDim2.new(0, 10, 0, 0)
				label.BackgroundTransparency = 1
				label.Font = Enum.Font.GothamBold
				label.TextSize = 13
				label.Text = seccion
				label.TextXAlignment = Enum.TextXAlignment.Left
				pthemed(label, "TextColor3", "accent")

				orden = orden + 1
				ultimaSeccion = seccion
			end
			datos.frame.Visible = true
			datos.frame.LayoutOrder = orden
			orden = orden + 1
		end

		hayVisiblesLocal = (#jugadoresVisibles > 0)
		actualizarSinResultados()

		local total = 0
		for _ in pairs(tarjetas) do total = total + 1 end
		if hayFiltro then
			titulo.Text = "Jugadores: " .. #jugadoresVisibles .. " / " .. total
		else
			titulo.Text = "Jugadores: " .. total
		end
	end

	function actualizarSinResultados()
		local hayFiltro = (cajaBusqueda.Text ~= "")
		local hayJugadores = (next(tarjetas) ~= nil)
		sinResultados.Visible =
			(not globalActivo) and (not hayVisiblesLocal) and (hayJugadores or hayFiltro)
	end

	local _revelarIdx = 0
	local function revelarTarjeta(tarjeta, bordeTarjeta, elementos)
		if not store.animations then return end
		_revelarIdx = _revelarIdx + 1

		tarjeta.BackgroundTransparency = 1
		bordeTarjeta.Transparency = 1
		for _, elemento in ipairs(elementos) do elemento.TextTransparency = 1 end

		local imgs = {}
		for _, ch in ipairs(tarjeta:GetDescendants()) do
			if ch:IsA("ImageLabel") or ch:IsA("ImageButton") then
				imgs[#imgs + 1] = { inst = ch, orig = ch.ImageTransparency }
				ch.ImageTransparency = 1
			end
		end

		local scale = Instance.new("UIScale", tarjeta)
		scale.Scale = 0.90

		task.defer(function()
			task.wait()
			if not tarjeta.Parent then
				if scale then scale:Destroy() end
				return
			end

			TweenService:Create(scale, TweenInfo.new(0.42, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				Scale = 1,
			}):Play()
			local nxt = _G.NXTheme
			local glassT = (nxt and nxt.isGlow and nxt.isGlow()) and 0.35 or 0.25
			TweenService:Create(tarjeta, TweenInfo.new(0.40, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				BackgroundTransparency = glassT,
			}):Play()
			TweenService:Create(bordeTarjeta, TweenInfo.new(0.38, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Transparency = 0.6,
			}):Play()
			task.delay(0.07, function()
				for _, elemento in ipairs(elementos) do
					if elemento.Parent then
						TweenService:Create(elemento, TweenInfo.new(0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
							TextTransparency = 0,
						}):Play()
					end
				end
				for _, im in ipairs(imgs) do
					if im.inst.Parent then
						TweenService:Create(im.inst, TweenInfo.new(0.26, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
							ImageTransparency = im.orig,
						}):Play()
					end
				end
			end)
			task.delay(0.55, function()
				if scale and scale.Parent then scale:Destroy() end
			end)
		end)
	end

	-- ====================== CREAR TARJETA (jugador del servidor) ======================
	local function crearTarjeta(plr, diferir)
		if tarjetas[plr] then return end
		local userId = plr.UserId

		local tarjeta = Instance.new("Frame", scroll)
		tarjeta.Name = "Tarjeta_" .. plr.Name
		tarjeta.Size = UDim2.new(1, -16, 0, 62)
		tarjeta.BorderSizePixel = 0
		tarjeta.LayoutOrder = 0
		tarjeta.ClipsDescendants = true
		pthemed(tarjeta, "BackgroundColor3", "card")
		Instance.new("UICorner", tarjeta).CornerRadius = UDim.new(0, 12)
		do
			local function applyCardGlass()
				local nxt = _G.NXTheme
				local isGlow = nxt and nxt.isGlow and nxt.isGlow()
				tarjeta.BackgroundTransparency = isGlow and 0.35 or 0.25
			end
			applyCardGlass()
			local stop = onPrepaint(applyCardGlass)
			tarjeta.Destroying:Connect(stop)
		end
		do
			local grad = Instance.new("UIGradient", tarjeta)
			grad.Rotation = 135
			local function applyGrad()
				local nxt = _G.NXTheme
				local isGlow = nxt and nxt.isGlow and nxt.isGlow()
				if isGlow then
					grad.Color = ColorSequence.new({
						ColorSequenceKeypoint.new(0, Color3.fromRGB(120, 210, 255)),
						ColorSequenceKeypoint.new(0.5, col("card")),
						ColorSequenceKeypoint.new(1, col("card")),
					})
					grad.Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.78),
						NumberSequenceKeypoint.new(0.4, 0.92),
						NumberSequenceKeypoint.new(1, 1),
					})
				else
					grad.Color = ColorSequence.new(Color3.new(1, 1, 1))
					grad.Transparency = NumberSequence.new(0, 0.5)
				end
			end
			applyGrad()
			local stop = onPrepaint(applyGrad)
			tarjeta.Destroying:Connect(stop)
		end
		local tStroke = Instance.new("UIStroke", tarjeta)
		tStroke.Thickness = 1; tStroke.Transparency = 0.6
		tStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		pthemed(tStroke, "Color", "border")

		local stopCardPrepaint = onPrepaint(function()
			if tarjeta.Parent then
				pcall(function() tStroke.Color = col("border") end)
				pcall(function() tarjeta.BackgroundColor3 = col("card") end)
			end
		end)
		tarjeta.Destroying:Connect(stopCardPrepaint)

		local avatar = Instance.new("ImageLabel", tarjeta)
		avatar.Size = UDim2.new(0, 40, 0, 40)
		avatar.Position = UDim2.new(0, 11, 0, 11)
		avatar.BorderSizePixel = 0
		pthemed(avatar, "BackgroundColor3", "avatarBg")
		Instance.new("UICorner", avatar).CornerRadius = UDim.new(0, 20)
		_G.NXFoto(avatar, userId)

		local labelDisplay = Instance.new("TextLabel", tarjeta)
		labelDisplay.Size = UDim2.new(1, -68, 0, 20)
		labelDisplay.Position = UDim2.new(0, 60, 0, 21)
		labelDisplay.BackgroundTransparency = 1
		labelDisplay.Font = Enum.Font.GothamBold
		labelDisplay.TextSize = 14
		labelDisplay.Text = plr.DisplayName
		labelDisplay.TextXAlignment = Enum.TextXAlignment.Left
		labelDisplay.TextTruncate = Enum.TextTruncate.AtEnd
		pthemed(labelDisplay, "TextColor3", "text")

		local labelUser = Instance.new("TextLabel", tarjeta)
		labelUser.Size = UDim2.new(1, -68, 0, 16)
		labelUser.Position = UDim2.new(0, 60, 0, 30)
		labelUser.BackgroundTransparency = 1
		labelUser.Font = Enum.Font.Gotham
		labelUser.TextSize = 12
		labelUser.Text = "@" .. plr.Name
		labelUser.TextXAlignment = Enum.TextXAlignment.Left
		labelUser.TextTruncate = Enum.TextTruncate.AtEnd
		pthemed(labelUser, "TextColor3", "subtext")
		labelUser.TextTransparency = 1

		local btnAnalizar = Instance.new("TextButton", tarjeta)
		btnAnalizar.Size = UDim2.new(1, -22, 0, 28)
		btnAnalizar.Position = UDim2.new(0, 11, 0, 54)
		btnAnalizar.Text = "Analizar"
		btnAnalizar.Font = Enum.Font.GothamBold
		btnAnalizar.TextSize = 13
		btnAnalizar.BorderSizePixel = 0
		btnAnalizar.AutoButtonColor = false
		Instance.new("UICorner", btnAnalizar).CornerRadius = UDim.new(0, 8)
		pthemed(btnAnalizar, "BackgroundColor3", "surface")
		pthemed(btnAnalizar, "TextColor3", "text")
		local btnStroke = Instance.new("UIStroke", btnAnalizar)
		btnStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		btnStroke.Thickness = 1
		btnStroke.Transparency = 1
		pthemed(btnStroke, "Color", "border")
		do
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			if isGlow then
				btnStroke.Color = Color3.fromRGB(255, 255, 255)
				local btnGlowGrad = Instance.new("UIGradient", btnStroke)
				btnGlowGrad.Rotation = 0
				btnGlowGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0.00, Color3.fromRGB(180, 180, 190)),
					ColorSequenceKeypoint.new(0.15, Color3.fromRGB(220, 220, 230)),
					ColorSequenceKeypoint.new(0.30, Color3.fromRGB(255, 255, 255)),
					ColorSequenceKeypoint.new(0.45, Color3.fromRGB(220, 220, 230)),
					ColorSequenceKeypoint.new(1.00, Color3.fromRGB(180, 180, 190)),
				})
			end
		end
		btnAnalizar.BackgroundTransparency = 1
		btnAnalizar.TextTransparency = 1
		btnStroke.Transparency = 1
		btnAnalizar.Active = false
		btnAnalizar.MouseButton1Click:Connect(function()
			analizarEnAnalyzer(tostring(plr.UserId))
			cajaBusqueda.Text = ""
		end)

		do
			local btnGlowG = btnStroke and btnStroke:FindFirstChildOfClass("UIGradient")
			if btnGlowG then table.insert(cardGlowGrads, btnGlowG) end
		end

		local hoverActive = false
		local hoverTw, leaveTw
		local CARD_H_NORMAL = 62
		local CARD_H_HOVER = 92

		tarjeta.InputBegan:Connect(function(i)
			if i.UserInputType ~= Enum.UserInputType.MouseMovement then return end
			hoverActive = true
			if leaveTw then pcall(function() leaveTw:Cancel() end) end

			local info = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

			hoverTw = TweenService:Create(tarjeta, info, {
				Size = UDim2.new(1, -16, 0, CARD_H_HOVER),
			})
			hoverTw:Play()

			TweenService:Create(avatar, info, {
				Position = UDim2.new(0, 11, 0, 8),
			}):Play()
			TweenService:Create(labelDisplay, info, {
				Position = UDim2.new(0, 60, 0, 10),
			}):Play()
			TweenService:Create(labelUser, info, {
				Position = UDim2.new(0, 60, 0, 30),
			}):Play()
			TweenService:Create(btnAnalizar, info, {
				Position = UDim2.new(0, 11, 0, 54),
			}):Play()

			labelUser.TextColor3 = Color3.fromRGB(255, 255, 255)
			TweenService:Create(labelUser, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				TextTransparency = 0,
			}):Play()

			btnAnalizar.Active = true
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			local targetBgT = isGlow and 0.45 or 0
			TweenService:Create(btnAnalizar, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				BackgroundTransparency = targetBgT,
				TextTransparency = 0,
			}):Play()
			TweenService:Create(btnStroke, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				Transparency = isGlow and 0.30 or 0.55,
			}):Play()

			TweenService:Create(tStroke, TweenInfo.new(0.12), { Transparency = 0.10 }):Play()
			TweenService:Create(tarjeta, TweenInfo.new(0.12), { BackgroundColor3 = lighten(col("card"), 0.03) }):Play()
		end)

		tarjeta.InputEnded:Connect(function(i)
			if i.UserInputType ~= Enum.UserInputType.MouseMovement then return end
			hoverActive = false
			if hoverTw then pcall(function() hoverTw:Cancel() end) end

			local info = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

			leaveTw = TweenService:Create(tarjeta, info, {
				Size = UDim2.new(1, -16, 0, CARD_H_NORMAL),
			})
			leaveTw:Play()

			TweenService:Create(avatar, info, {
				Position = UDim2.new(0, 11, 0, 11),
			}):Play()
			TweenService:Create(labelDisplay, info, {
				Position = UDim2.new(0, 60, 0, 21),
			}):Play()

			TweenService:Create(labelUser, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
				TextTransparency = 1,
			}):Play()

			TweenService:Create(btnAnalizar, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
				BackgroundTransparency = 1,
				TextTransparency = 1,
			}):Play()
			TweenService:Create(btnStroke, TweenInfo.new(0.18), { Transparency = 1 }):Play()
			task.delay(0.22, function()
				if not hoverActive and btnAnalizar and btnAnalizar.Parent then
					btnAnalizar.Active = false
				end
			end)

			TweenService:Create(tStroke, TweenInfo.new(0.18), { Transparency = 0.6 }):Play()
			TweenService:Create(tarjeta, TweenInfo.new(0.18), { BackgroundColor3 = col("card") }):Play()
		end)

		revelarTarjeta(tarjeta, tStroke, { labelDisplay })

		local datos = {
			frame = tarjeta, userId = userId,
			labelDisplay = labelDisplay, labelUser = labelUser,
			username = plr.Name, displayName = plr.DisplayName,
		}
		tarjetas[plr] = datos

		datos.displayNameConn = plr:GetPropertyChangedSignal("DisplayName"):Connect(function()
			datos.displayName = plr.DisplayName
			labelDisplay.Text = plr.DisplayName
			actualizarLista()
		end)

		if not diferir then actualizarLista() end
	end

	local function eliminarTarjeta(plr)
		local datos = tarjetas[plr]
		if datos then
			if datos.displayNameConn then
				pcall(function() datos.displayNameConn:Disconnect() end)
			end
			if datos.frame then datos.frame:Destroy() end
			tarjetas[plr] = nil
			actualizarLista()
		end
	end

	-- ====================== BÚSQUEDA GLOBAL (TODO ROBLOX vía API) ======================
	local SECCION_GLOBAL = "SeccionGlobal"
	local BASE_ORDEN_GLOBAL = 100000
	local GLOBAL_MAX = 12
	local globalHeaderLabel = nil
	local busquedaGlobalId = 0
	local hiloGlobal = nil

	local function limpiarGlobales()
		for _, hijo in ipairs(scroll:GetChildren()) do
			if hijo:IsA("Frame") and (hijo.Name == SECCION_GLOBAL or hijo.Name:find("^Global_")) then
				hijo:Destroy()
			end
		end
		globalHeaderLabel = nil
		numGlobales = 0
		globalActivo = false
	end

	local function crearHeaderGlobal(texto)
		local header = Instance.new("Frame", scroll)
		header.Name = SECCION_GLOBAL
		header.Size = UDim2.new(1, -16, 0, 24)
		header.BorderSizePixel = 0
		header.LayoutOrder = BASE_ORDEN_GLOBAL
		pthemed(header, "BackgroundColor3", "header")
		Instance.new("UICorner", header).CornerRadius = UDim.new(0, 8)
		local label = Instance.new("TextLabel", header)
		label.Size = UDim2.new(1, -16, 1, 0)
		label.Position = UDim2.new(0, 10, 0, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextSize = 13
		label.Text = texto
		label.TextXAlignment = Enum.TextXAlignment.Left
		pthemed(label, "TextColor3", "globe")
		globalHeaderLabel = label
		globalActivo = true
	end

	-- Tarjeta de un resultado global (no es un Player del servidor).
	local function crearTarjetaGlobal(info, orden)
		local tarjeta = Instance.new("Frame", scroll)
		tarjeta.Name = "Global_" .. info.id
		tarjeta.Size = UDim2.new(1, -16, 0, 62)
		tarjeta.BorderSizePixel = 0
		tarjeta.LayoutOrder = orden
		tarjeta.ClipsDescendants = true
		pthemed(tarjeta, "BackgroundColor3", "card")
		Instance.new("UICorner", tarjeta).CornerRadius = UDim.new(0, 12)
		local gStroke = Instance.new("UIStroke", tarjeta)
		gStroke.Thickness = 1; gStroke.Transparency = 0.6
		gStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		pthemed(gStroke, "Color", "border")

		-- Filito de acento a la izquierda pa' distinguir lo global del servidor
		local marca = Instance.new("Frame", tarjeta)
		marca.Size = UDim2.new(0, 3, 1, -12)
		marca.Position = UDim2.new(0, 0, 0, 6)
		marca.BorderSizePixel = 0
		pthemed(marca, "BackgroundColor3", "globe")
		Instance.new("UICorner", marca).CornerRadius = UDim.new(0, 2)

		local avatar = Instance.new("ImageLabel", tarjeta)
		avatar.Size = UDim2.new(0, 40, 0, 40)
		avatar.Position = UDim2.new(0, 11, 0, 11)
		avatar.BorderSizePixel = 0
		pthemed(avatar, "BackgroundColor3", "avatarBg")
		Instance.new("UICorner", avatar).CornerRadius = UDim.new(0, 20)
		_G.NXFoto(avatar, info.id)

		local labelDisplay = Instance.new("TextLabel", tarjeta)
		labelDisplay.Size = UDim2.new(1, -68, 0, 20)
		labelDisplay.Position = UDim2.new(0, 60, 0, 21)
		labelDisplay.BackgroundTransparency = 1
		labelDisplay.Font = Enum.Font.GothamBold
		labelDisplay.TextSize = 14
		labelDisplay.Text = info.displayName
		labelDisplay.TextXAlignment = Enum.TextXAlignment.Left
		labelDisplay.TextTruncate = Enum.TextTruncate.AtEnd
		pthemed(labelDisplay, "TextColor3", "text")

		local labelUser = Instance.new("TextLabel", tarjeta)
		labelUser.Size = UDim2.new(1, -68, 0, 16)
		labelUser.Position = UDim2.new(0, 60, 0, 30)
		labelUser.BackgroundTransparency = 1
		labelUser.Font = Enum.Font.Gotham
		labelUser.TextSize = 12
		labelUser.Text = "@" .. info.name
		labelUser.TextXAlignment = Enum.TextXAlignment.Left
		labelUser.TextTruncate = Enum.TextTruncate.AtEnd
		pthemed(labelUser, "TextColor3", "subtext")
		labelUser.TextTransparency = 1

		local btnAnalizar = Instance.new("TextButton", tarjeta)
		btnAnalizar.Size = UDim2.new(1, -22, 0, 28)
		btnAnalizar.Position = UDim2.new(0, 11, 0, 54)
		btnAnalizar.Text = "Analizar"
		btnAnalizar.Font = Enum.Font.GothamBold
		btnAnalizar.TextSize = 13
		btnAnalizar.BorderSizePixel = 0
		btnAnalizar.AutoButtonColor = false
		Instance.new("UICorner", btnAnalizar).CornerRadius = UDim.new(0, 8)
		pthemed(btnAnalizar, "BackgroundColor3", "surface")
		pthemed(btnAnalizar, "TextColor3", "text")
		local btnStroke = Instance.new("UIStroke", btnAnalizar)
		btnStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		btnStroke.Thickness = 1
		btnStroke.Transparency = 1
		pthemed(btnStroke, "Color", "border")
		do
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			if isGlow then
				btnStroke.Color = Color3.fromRGB(255, 255, 255)
				local btnGlowGrad = Instance.new("UIGradient", btnStroke)
				btnGlowGrad.Rotation = 0
				btnGlowGrad.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0.00, Color3.fromRGB(180, 180, 190)),
					ColorSequenceKeypoint.new(0.15, Color3.fromRGB(220, 220, 230)),
					ColorSequenceKeypoint.new(0.30, Color3.fromRGB(255, 255, 255)),
					ColorSequenceKeypoint.new(0.45, Color3.fromRGB(220, 220, 230)),
					ColorSequenceKeypoint.new(1.00, Color3.fromRGB(180, 180, 190)),
				})
			end
		end
		btnAnalizar.BackgroundTransparency = 1
		btnAnalizar.TextTransparency = 1
		btnStroke.Transparency = 1
		btnAnalizar.Active = false
		btnAnalizar.MouseButton1Click:Connect(function()
			analizarEnAnalyzer(tostring(info.id))
			cajaBusqueda.Text = ""
		end)

		do
			local btnGlowG = btnStroke and btnStroke:FindFirstChildOfClass("UIGradient")
			if btnGlowG then table.insert(cardGlowGrads, btnGlowG) end
		end

		local gHoverActive = false
		local gHoverTw, gLeaveTw
		local G_CARD_H_NORMAL = 62
		local G_CARD_H_HOVER = 92

		tarjeta.InputBegan:Connect(function(i)
			if i.UserInputType ~= Enum.UserInputType.MouseMovement then return end
			gHoverActive = true
			if gLeaveTw then pcall(function() gLeaveTw:Cancel() end) end

			local twInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

			gHoverTw = TweenService:Create(tarjeta, twInfo, {
				Size = UDim2.new(1, -16, 0, G_CARD_H_HOVER),
			})
			gHoverTw:Play()

			TweenService:Create(avatar, twInfo, {
				Position = UDim2.new(0, 11, 0, 8),
			}):Play()
			TweenService:Create(labelDisplay, twInfo, {
				Position = UDim2.new(0, 60, 0, 10),
			}):Play()
			TweenService:Create(labelUser, twInfo, {
				Position = UDim2.new(0, 60, 0, 30),
			}):Play()
			TweenService:Create(btnAnalizar, twInfo, {
				Position = UDim2.new(0, 11, 0, 54),
			}):Play()

			labelUser.TextColor3 = Color3.fromRGB(255, 255, 255)
			TweenService:Create(labelUser, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				TextTransparency = 0,
			}):Play()

			btnAnalizar.Active = true
			local nxt = _G.NXTheme
			local isGlow = nxt and nxt.isGlow and nxt.isGlow()
			local targetBgT = isGlow and 0.45 or 0
			TweenService:Create(btnAnalizar, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				BackgroundTransparency = targetBgT,
				TextTransparency = 0,
			}):Play()
			TweenService:Create(btnStroke, TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
				Transparency = isGlow and 0.30 or 0.55,
			}):Play()

			TweenService:Create(gStroke, TweenInfo.new(0.12), { Transparency = 0.10 }):Play()
			TweenService:Create(tarjeta, TweenInfo.new(0.12), { BackgroundColor3 = lighten(col("card"), 0.03) }):Play()
		end)

		tarjeta.InputEnded:Connect(function(i)
			if i.UserInputType ~= Enum.UserInputType.MouseMovement then return end
			gHoverActive = false
			if gHoverTw then pcall(function() gHoverTw:Cancel() end) end

			local twInfo = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.In)

			gLeaveTw = TweenService:Create(tarjeta, twInfo, {
				Size = UDim2.new(1, -16, 0, G_CARD_H_NORMAL),
			})
			gLeaveTw:Play()

			TweenService:Create(avatar, twInfo, {
				Position = UDim2.new(0, 11, 0, 11),
			}):Play()
			TweenService:Create(labelDisplay, twInfo, {
				Position = UDim2.new(0, 60, 0, 21),
			}):Play()

			TweenService:Create(labelUser, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
				TextTransparency = 1,
			}):Play()

			TweenService:Create(btnAnalizar, TweenInfo.new(0.18, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
				BackgroundTransparency = 1,
				TextTransparency = 1,
			}):Play()
			TweenService:Create(btnStroke, TweenInfo.new(0.18), { Transparency = 1 }):Play()
			task.delay(0.22, function()
				if not gHoverActive and btnAnalizar and btnAnalizar.Parent then
					btnAnalizar.Active = false
				end
			end)

			TweenService:Create(gStroke, TweenInfo.new(0.18), { Transparency = 0.6 }):Play()
			TweenService:Create(tarjeta, TweenInfo.new(0.18), { BackgroundColor3 = col("card") }):Play()
		end)

		revelarTarjeta(tarjeta, gStroke, { labelDisplay })
	end

	local function buscarGlobal(textoCrudo)
		busquedaGlobalId = busquedaGlobalId + 1
		local myId = busquedaGlobalId
		if hiloGlobal then pcall(task.cancel, hiloGlobal); hiloGlobal = nil end

		local texto = (textoCrudo or ""):gsub("^%s+", ""):gsub("%s+$", "")
		if #texto < 3 then
			limpiarGlobales()
			actualizarSinResultados()
			return
		end

		limpiarGlobales()
		crearHeaderGlobal("Roblox — buscando…")
		actualizarSinResultados()

		hiloGlobal = task.delay(0.45, function()
			hiloGlobal = nil
			if myId ~= busquedaGlobalId then return end

			-- jugadores del servidor → se excluyen de "Roblox" (ya salen arriba)
			local enServidor = {}
			for plr, _ in pairs(tarjetas) do enServidor[plr.UserId] = true end

			-- acumulador con dedupe; marcamos los EXACTOS pa' subirlos arriba
			local resultados, vistos = {}, {}
			local function add(u, exacto)
				local id = u and u.id
				if not id or enServidor[id] or vistos[id] then return end
				vistos[id] = true
				table.insert(resultados, {
					id = id,
					name = u.name or u.requestedUsername or "?",
					displayName = u.displayName or u.name or "?",
					exacto = exacto and true or false,
				})
			end

			-- 1) EXACTO por username (POST, sin sesión): encuentra el nombre tal cual
			local exactData = apiPost("https://users.roblox.com/v1/usernames/users", {
				usernames = { texto }, excludeBannedUsers = false,
			})
			if myId ~= busquedaGlobalId then return end
			if exactData and type(exactData.data) == "table" then
				for _, u in ipairs(exactData.data) do add(u, true) end
			end

			-- 2) DIFUSO por keyword (GET): coincidencias parciales en todo Roblox
			-- FIX (2026-07-26): Roblox solo acepta limit = 10, 25, 50 o 100. Con
			-- GLOBAL_MAX (12) la petición salía 400 y la búsqueda global entera
			-- estaba muerta. Se pide 25 y se recorta a GLOBAL_MAX al añadir.
			local url = "https://users.roblox.com/v1/users/search?keyword="
				.. HttpService:UrlEncode(texto) .. "&limit=25"
			local data = apiGet(url)
			if myId ~= busquedaGlobalId then return end
			if data and type(data.data) == "table" then
				for _, u in ipairs(data.data) do
					if #resultados >= GLOBAL_MAX then break end
					add(u, false)
				end
			end

			-- exactos primero, luego el resto (orden estable)
			table.sort(resultados, function(a, b)
				if a.exacto ~= b.exacto then return a.exacto end
				return false
			end)

			limpiarGlobales()
			if #resultados == 0 then
				if not exactData and not data then
					crearHeaderGlobal("Roblox — sin conexión a la API")
				else
					crearHeaderGlobal("Roblox — sin resultados")
				end
				numGlobales = 0
			else
				crearHeaderGlobal("Roblox (" .. #resultados .. ")")
				local orden = BASE_ORDEN_GLOBAL + 1
				for _, u in ipairs(resultados) do
					crearTarjetaGlobal(u, orden)
					orden = orden + 1
				end
				numGlobales = #resultados
			end
			actualizarSinResultados()
		end)
	end

	-- ====================== SUGERENCIAS (locales del servidor) ======================
	local function limpiarSugerencias()
		for _, hijo in ipairs(panelSugerencias:GetChildren()) do
			if hijo:IsA("TextButton") then hijo:Destroy() end
		end
	end

	local function mostrarSugerencias(texto)
		limpiarSugerencias()
		if texto == "" then panelSugerencias.Visible = false; return end

		local busqueda = texto:lower()
		local coincidencias = {}
		for plr, datos in pairs(tarjetas) do
			local idxUser    = string.find(datos.username:lower(),    busqueda, 1, true)
			local idxDisplay = string.find(datos.displayName:lower(), busqueda, 1, true)
			if idxUser or idxDisplay then
				local prioridad = math.min(idxUser or 999, idxDisplay or 999)
				table.insert(coincidencias, { plr = plr, datos = datos, prioridad = prioridad })
			end
		end
		if #coincidencias == 0 then panelSugerencias.Visible = false; return end
		table.sort(coincidencias, function(a, b) return a.prioridad < b.prioridad end)

		local maxMostrar = math.min(#coincidencias, 5)
		local ALTO_FILA = 28
		for i = 1, maxMostrar do
			local datos = coincidencias[i].datos
			local fila = Instance.new("TextButton", panelSugerencias)
			fila.Size = UDim2.new(1, 0, 0, ALTO_FILA)
			fila.BackgroundTransparency = 1
			fila.Text = ""
			fila.AutoButtonColor = false
			fila.BorderSizePixel = 0
			fila.LayoutOrder = i
			fila.ZIndex = 6
			pthemed(fila, "BackgroundColor3", "neutral")

			local txt = Instance.new("TextLabel", fila)
			txt.Size = UDim2.new(1, -16, 1, 0)
			txt.Position = UDim2.new(0, 10, 0, 0)
			txt.BackgroundTransparency = 1
			txt.Font = Enum.Font.Gotham
			txt.TextSize = 12
			txt.Text = datos.displayName .. "  ·  @" .. datos.username
			txt.TextXAlignment = Enum.TextXAlignment.Left
			txt.TextTruncate = Enum.TextTruncate.AtEnd
			txt.ZIndex = 7
			pthemed(txt, "TextColor3", "text")
			if store.animations then
				txt.TextTransparency = 1
				task.delay((i - 1) * 0.035, function()
					if txt.Parent then
						TweenService:Create(txt, TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
							TextTransparency = 0,
						}):Play()
					end
				end)
			end

			fila.MouseEnter:Connect(function()
				TweenService:Create(fila, TweenInfo.new(0.1), { BackgroundTransparency = 0 }):Play()
			end)
			fila.MouseLeave:Connect(function()
				TweenService:Create(fila, TweenInfo.new(0.15), { BackgroundTransparency = 1 }):Play()
			end)
			fila.MouseButton1Click:Connect(function()
				cajaBusqueda.Text = datos.username
				panelSugerencias.Visible = false
				actualizarLista()
			end)
		end

		panelSugerencias.Size = UDim2.new(1, -16, 0, maxMostrar * ALTO_FILA)
		panelSugerencias.Visible = true
	end

	-- ====================== EVENTOS DEL CAMPO DE BÚSQUEDA ======================
	cajaBusqueda:GetPropertyChangedSignal("Text"):Connect(function()
		actualizarLista()
		mostrarSugerencias(cajaBusqueda.Text)
		buscarGlobal(cajaBusqueda.Text)
	end)

	cajaBusqueda.FocusLost:Connect(function()
		onSearchBlur()
		task.delay(0.15, function()
			if panelSugerencias and panelSugerencias.Parent then
				panelSugerencias.Visible = false
			end
		end)
	end)

	-- ====================== EVENTOS DE JUGADORES ======================
	ltrack(Players.PlayerAdded:Connect(function(plr)
		crearTarjeta(plr)
	end))
	ltrack(Players.PlayerRemoving:Connect(function(plr) eliminarTarjeta(plr) end))

	-- ====================== ARRASTRE ======================
	do
		local dragInputConn, dragEndedConn
		local follow, tx, ty, cx, cy

		local function stopVentanaDrag()
			if dragInputConn then dragInputConn:Disconnect(); dragInputConn = nil end
			if dragEndedConn then dragEndedConn:Disconnect(); dragEndedConn = nil end
		end

		ltrack(encabezado.InputBegan:Connect(function(input)
			local t = input.UserInputType
			if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then return end
			local startMouse = input.Position
			stopVentanaDrag()
			if _ventanaTween then pcall(function() _ventanaTween:Cancel() end); _ventanaTween = nil end
			local vp = workspace.CurrentCamera.ViewportSize
			local p = ventana.Position
			local ox = p.X.Scale * vp.X + p.X.Offset
			local oy = p.Y.Scale * vp.Y + p.Y.Offset
			ventana.Position = UDim2.fromOffset(ox, oy)
			tx, ty, cx, cy = ox, oy, ox, oy
			if follow then follow:Disconnect(); follow = nil end
			follow = ltrack(game:GetService("RunService").RenderStepped:Connect(function(dt)
				local a = (store and store.animations == false) and 1 or (1 - math.exp(-dt * 22))
				cx = cx + (tx - cx) * a; cy = cy + (ty - cy) * a
				if not dragInputConn and math.abs(tx - cx) < 0.5 and math.abs(ty - cy) < 0.5 then
					cx, cy = tx, ty
					follow:Disconnect(); follow = nil
					posGuardada = UDim2.fromOffset(math.round(tx), math.round(ty))
				end
				ventana.Position = UDim2.fromOffset(math.round(cx), math.round(cy))
			end))

			dragInputConn = ltrack(UserInputService.InputChanged:Connect(function(i)
				if i.UserInputType == Enum.UserInputType.MouseMovement
					or i.UserInputType == Enum.UserInputType.Touch then
					local d = i.Position - startMouse
					tx, ty = ox + d.X, oy + d.Y
					if store and store.animations == false then ventana.Position = UDim2.fromOffset(math.round(tx), math.round(ty)) end
				end
			end))

			dragEndedConn = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					posGuardada = UDim2.fromOffset(math.round(tx), math.round(ty))
					stopVentanaDrag()
				end
			end)
		end))
	end

	-- ====================== INICIALIZACIÓN ======================
	do
		local jugadores = Players:GetPlayers()
		local BATCH = 4
		for i = 1, #jugadores do
			local plr = jugadores[i]
			if plr and plr.Parent then
				crearTarjeta(plr, true)
			end
			if i % BATCH == 0 and i < #jugadores then
				task.wait()
			end
		end
		actualizarLista()
	end

	-- open animation: fade in only
	do
		local nxt = _G.NXTheme
		local isGlow = nxt and nxt.isGlow and nxt.isGlow()
		local finalBgT = _G.NXDS.VIDRIO.lista / (isGlow and 0.4 or 1)
		ventana.BackgroundTransparency = finalBgT + 0.35
		TweenService:Create(ventana, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = finalBgT }):Play()
	end

	-- ====================== DOCKING (ancla la Lista a la derecha del Analyzer) ======================
	-- Lee la posición/tamaño REAL del Analyzer al primer frame y se pega a su
	-- derecha con un gap. Defensivo: reintenta una vez si AbsoluteSize aún no
	-- está calculado (ejecutores lentos). Si el Analyzer no está cargado, se
	-- queda con el fallback inicial (posición fija a la derecha del centro).
	local DOCK_GAP = 8
	local function dockNextToAnalyzer()
		local agui = _G.NXCapa.buscar("UtilityPanel")
		local awin = agui and agui:FindFirstChild("main")
		if not awin then return false end
		local aSize = awin.Size
		if aSize.X.Offset <= 0 and aSize.X.Scale <= 0 then return false end
		local vp = workspace.CurrentCamera.ViewportSize
		local ap = awin.Position
		local ax = ap.X.Scale * vp.X + ap.X.Offset
		local ay = ap.Y.Scale * vp.Y + ap.Y.Offset
		local aw = aSize.X.Scale * vp.X + aSize.X.Offset
		-- Si a la derecha pisaría el leaderboard, se ancla a la izquierda (si cabe).
		local x = ax + aw + DOCK_GAP
		local tabla = _G.NXCapa.buscar("PrismBoard")
		local panel = tabla and tabla:FindFirstChild("Panel")
		if panel then
			local w = math.max(panel.Size.X.Offset, 370)      -- 370 = tabla con 2 stats
			local izq = ax - ANCHO - DOCK_GAP
			if x + ANCHO > vp.X - 16 - w and izq >= 8 then x = izq end
		end
		ventana.Position = UDim2.fromOffset(x, ay)
		posGuardada = ventana.Position
		return true
	end
	task.defer(function()
		if not dockNextToAnalyzer() then
			task.wait(0.1)
			dockNextToAnalyzer()
		end

	end)

	print("[Lista de Jugadores v2.5] Cargada · UI rediseñada + animaciones.")
end)()

-- ╔══════════════════════════════════════════════════════════════════════╗
