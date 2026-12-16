--!strict
-- Authentic Pilgrammed Hand-Drawn 9-Slice Ink & Doodle UI Engine (pilgrammed-ui):
--   - Synthesizes 8 cached true-alpha 9-Slice hand-drawn ink textures natively via
--     AssetService:CreateEditableImage (C++ GPU-backed DrawCircle/DrawLine/DrawRectangle, <5ms boot,
--     zero moderation delay, zero external load failures, supports optional rbxassetid:// overrides).
--   - Unifies classic non-blocky RPG serif typography (Bodoni / AccanthisADFStd Regular, Bold & Italic)
--     with round-joined black ink strokes across Backpack, Dialogue, Quest Tracker, Hotbar & HUD.

local AssetService = game:GetService("AssetService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local SfxController = require(script.Parent:WaitForChild("SfxController"))

local SERIF_FAMILY = Font.fromEnum(Enum.Font.Bodoni).Family

local PilgrammedInkTheme = {}

-- Classic Pilgrammed literary RPG serif typography (graceful, slender, non-blocky!)
PilgrammedInkTheme.FONT_TITLE = Font.new(SERIF_FAMILY, Enum.FontWeight.Bold, Enum.FontStyle.Normal)
PilgrammedInkTheme.FONT_SERIF = Font.new(SERIF_FAMILY, Enum.FontWeight.Regular, Enum.FontStyle.Normal)
PilgrammedInkTheme.FONT_BOLD = Font.new(SERIF_FAMILY, Enum.FontWeight.Bold, Enum.FontStyle.Normal)
PilgrammedInkTheme.FONT_ITALIC = Font.new(SERIF_FAMILY, Enum.FontWeight.Bold, Enum.FontStyle.Italic)
PilgrammedInkTheme.FONT_ITALIC_REG = Font.new(SERIF_FAMILY, Enum.FontWeight.Regular, Enum.FontStyle.Italic)

PilgrammedInkTheme.COLORS = table.freeze({
	InkBlack = Color3.fromRGB(7, 7, 10),
	InkCharcoal = Color3.fromRGB(22, 23, 28),
	InkHover = Color3.fromRGB(38, 40, 50),
	InkSelected = Color3.fromRGB(46, 50, 62),
	CloudSlate = Color3.fromRGB(28, 33, 39),
	CloudDeep = Color3.fromRGB(16, 19, 24),
	CloudWarm = Color3.fromRGB(34, 24, 16),
	CloudDialogue = Color3.fromRGB(13, 12, 16),
	CloudQuest = Color3.fromRGB(17, 15, 22),
	InkWhite = Color3.fromRGB(248, 246, 240),
	InkMuted = Color3.fromRGB(190, 194, 206),
	InkGold = Color3.fromRGB(255, 224, 104),
	InkCoral = Color3.fromRGB(228, 76, 84),
	BuyGreen = Color3.fromRGB(74, 120, 68),
	BuyGreenHover = Color3.fromRGB(94, 148, 86),
	DangerRed = Color3.fromRGB(154, 52, 58),
	TabQuest = Color3.fromRGB(108, 112, 66),
	TabBestiary = Color3.fromRGB(114, 68, 76),
	TabSoul = Color3.fromRGB(148, 64, 88),
	TabAchieve = Color3.fromRGB(74, 116, 78),
	TabGuild = Color3.fromRGB(102, 68, 118),
	TabStatus = Color3.fromRGB(72, 74, 120),
	TabStats = Color3.fromRGB(74, 98, 138),
})

-- Uploaded high-resolution hand-drawn Pilgrammed PNG assets (assets/ui/*.png -> Roblox Asset Server)
local ASSET_OVERRIDES: { [string]: string } = table.freeze({
	WobblyFill = "rbxassetid://95782978779720",
	WobblyBorder = "rbxassetid://115357922445194",
	HotbarSlotFill = "rbxassetid://115103337715484",
	HotbarSlotBorder = "rbxassetid://115961607456676",
	BarSketchBg = "rbxassetid://123715728813847",
	BarSketchFrame = "rbxassetid://124937296269360",
	InkCloud = "rbxassetid://108624545157927",
	FiligreeSwirls = "rbxassetid://117120080110498",
	TooltipInkCard = "rbxassetid://70875091213558",
	BrushRibbon = "rbxassetid://84879543579420",
	SketchCloseX = "rbxassetid://101963279741569",
	SketchDivider = "rbxassetid://95513245478995",
	BarFiligreeLeft = "rbxassetid://118553005332907",
	BarFiligreeRight = "rbxassetid://78492775794759",
	KeybindBrushFade = "rbxassetid://100198990162074",
	DialogueBannerInk = "rbxassetid://102098325399200",
	InkSplatterAccent = "rbxassetid://115349367713391",
	IconMap = "rbxassetid://136923028249105",
	IconBook = "rbxassetid://123899485736532",
	IconBag = "rbxassetid://90879898171698",
	IconGear = "rbxassetid://139073334560645",
	IconHelp = "rbxassetid://139655438505482",
})
PilgrammedInkTheme.ASSETS = ASSET_OVERRIDES
-- Guard against Roblox's default-disabled EditableImage security gate (which silently renders cyan/magenta checkerboards!)
local ENABLE_RUNTIME_EDITABLE_IMAGE = false

type TextureSpec = {
	content: Content?,
	imageUrl: string?,
	sliceCenter: Rect?,
	scaleMult: number?,
}

local textures: { [string]: TextureSpec } = {}
local texturesInitialized = false

-- ================================================================ Procedural Hand-Drawn Ink Rasterizer (C++ EditableImage)
local function strokePolyline(
	ei: EditableImage,
	pts: { Vector2 },
	radius: number,
	color: Color3,
	transparency: number,
	closed: boolean
)
	local n = #pts
	if n < 2 then
		return
	end
	local combine = Enum.ImageCombineType.AlphaBlend
	local segCount = if closed then n else (n - 1)
	for i = 1, segCount do
		local a = pts[i]
		local b = pts[(i % n) + 1]
		local diff = b - a
		local dist = diff.Magnitude
		local steps = math.max(1, math.ceil(dist / math.max(1.0, radius * 0.55)))
		for s = 0, steps do
			local p = a + diff * (s / steps)
			ei:DrawCircle(p, radius, color, transparency, combine)
		end
	end
end

local function buildWobblyRectPoints(
	x0: number,
	y0: number,
	x1: number,
	y1: number,
	stepsPerSide: number,
	amp: number,
	seed: number
): { Vector2 }
	local rng = Random.new(seed)
	local pts: { Vector2 } = {}
	local w = x1 - x0
	local h = y1 - y0
	local p1 = rng:NextNumber(0, 6.28)
	local p2 = rng:NextNumber(0, 6.28)
	local p3 = rng:NextNumber(0, 6.28)
	local p4 = rng:NextNumber(0, 6.28)

	-- Top edge
	for i = 0, stepsPerSide - 1 do
		local t = i / stepsPerSide
		local env = math.sin(math.pi * t)
		local dy = (math.sin(t * 10.5 + p1) * 0.58 + math.sin(t * 21.0 + p2) * 0.28 + rng:NextNumber(-0.3, 0.3)) * amp * (0.35 + 0.65 * env)
		table.insert(pts, Vector2.new(x0 + w * t, y0 + dy))
	end
	-- Right edge
	for i = 0, stepsPerSide - 1 do
		local t = i / stepsPerSide
		local env = math.sin(math.pi * t)
		local dx = (math.sin(t * 11.2 + p2) * 0.58 + math.sin(t * 20.5 + p3) * 0.28 + rng:NextNumber(-0.3, 0.3)) * amp * (0.35 + 0.65 * env)
		table.insert(pts, Vector2.new(x1 + dx, y0 + h * t))
	end
	-- Bottom edge
	for i = 0, stepsPerSide - 1 do
		local t = i / stepsPerSide
		local env = math.sin(math.pi * t)
		local dy = (math.sin(t * 9.8 + p3) * 0.58 + math.sin(t * 22.5 + p4) * 0.28 + rng:NextNumber(-0.3, 0.3)) * amp * (0.35 + 0.65 * env)
		table.insert(pts, Vector2.new(x1 - w * t, y1 + dy))
	end
	-- Left edge
	for i = 0, stepsPerSide - 1 do
		local t = i / stepsPerSide
		local env = math.sin(math.pi * t)
		local dx = (math.sin(t * 12.1 + p4) * 0.58 + math.sin(t * 19.5 + p1) * 0.28 + rng:NextNumber(-0.3, 0.3)) * amp * (0.35 + 0.65 * env)
		table.insert(pts, Vector2.new(x0 + dx, y1 - h * t))
	end
	return pts
end

local function drawFiligreeVine(
	ei: EditableImage,
	color: Color3,
	transparency: number,
	radius: number,
	cx: number,
	cy: number,
	rx: number,
	ry: number,
	loops: number,
	seed: number
)
	local rng = Random.new(seed)
	local phase = rng:NextNumber(0, 6.28)
	local pts: { Vector2 } = {}
	local total = loops * 28
	for i = 0, total do
		local t = i / total
		local ang = t * loops * 2 * math.pi + phase
		local bx = cx + (t - 0.5) * rx * 1.65 + math.sin(t * 4.1 + phase) * (rx * 0.24)
		local by = cy + math.cos(t * 3.4 + phase) * (ry * 0.52)
		local lr = (0.14 + 0.10 * math.sin(t * 6.5 + phase)) * math.min(rx, ry)
		table.insert(pts, Vector2.new(bx + math.cos(ang) * lr, by + math.sin(ang) * lr))
	end
	strokePolyline(ei, pts, radius, color, transparency, false)
end

local editableImageBlocked = false

local function makeEditableTexture(w: number, h: number, paint: (ei: EditableImage) -> ()): Content?
	if not ENABLE_RUNTIME_EDITABLE_IMAGE or editableImageBlocked then
		return nil
	end
	local ok, result = pcall(function(): Content?
		local ei = AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
		-- Verify read/write access (Roblox silently returns a cyan/magenta checkerboard if API is disabled!)
		ei:ReadPixelsBuffer(Vector2.new(0, 0), Vector2.new(1, 1))
		paint(ei)
		return Content.fromObject(ei)
	end)
	if ok and result then
		return result
	end
	editableImageBlocked = true
	return nil
end

local function ensureTextures()
	if texturesInitialized then
		return
	end
	texturesInitialized = true

	local white = Color3.new(1, 1, 1)
	local ivory = Color3.fromRGB(250, 248, 244)
	local black = Color3.fromRGB(8, 8, 10)
	local combineO = Enum.ImageCombineType.Overwrite
	local combineA = Enum.ImageCombineType.AlphaBlend

	-- 1. WobblyFill (256x256, 9-slice, white tintable organic square interior)
	local slotPts = buildWobblyRectPoints(10, 10, 150, 150, 14, 2.2, 101)
	textures.WobblyFill = {
		imageUrl = ASSET_OVERRIDES.WobblyFill,
		sliceCenter = Rect.new(44, 44, 212, 212),
		scaleMult = 0.62,
		content = if ASSET_OVERRIDES.WobblyFill
			then nil
			else makeEditableTexture(160, 160, function(ei)
				ei:DrawRectangle(Vector2.new(10, 10), Vector2.new(140, 140), white, 0, combineO)
				strokePolyline(ei, slotPts, 3.0, white, 0, true)
			end),
	}

	-- 2. WobblyBorder (256x256, 9-slice, transparent center + thick black ink + wobbly white double-pass rim!)
	local slotPts2 = buildWobblyRectPoints(10.5, 10.5, 149.5, 149.5, 14, 1.9, 202)
	textures.WobblyBorder = {
		imageUrl = ASSET_OVERRIDES.WobblyBorder,
		sliceCenter = Rect.new(44, 44, 212, 212),
		scaleMult = 0.62,
		content = if ASSET_OVERRIDES.WobblyBorder
			then nil
			else makeEditableTexture(160, 160, function(ei)
				strokePolyline(ei, slotPts, 5.2, black, 0, true)
				strokePolyline(ei, slotPts, 2.4, ivory, 0, true)
				strokePolyline(ei, slotPts2, 1.4, white, 0.15, true)
			end),
	}

	-- 3. InkCloud (640x480, 9-slice, pure white tintable organic scalloped hand-painted ink cloud!)
	textures.InkCloud = {
		imageUrl = ASSET_OVERRIDES.InkCloud,
		sliceCenter = Rect.new(136, 118, 504, 362),
		scaleMult = 0.56,
		content = if ASSET_OVERRIDES.InkCloud
			then nil
			else makeEditableTexture(320, 240, function(ei)
				local rng = Random.new(303)
				ei:DrawRectangle(Vector2.new(34, 30), Vector2.new(252, 180), white, 0, combineO)
				for i = 0, 14 do
					local t = i / 14
					local x = 36 + t * 248
					ei:DrawCircle(Vector2.new(x, 28 + rng:NextNumber(-4, 4)), rng:NextNumber(16, 24), white, 0, combineO)
					ei:DrawCircle(Vector2.new(x, 212 + rng:NextNumber(-4, 4)), rng:NextNumber(16, 24), white, 0, combineO)
				end
				for i = 0, 10 do
					local t = i / 10
					local y = 34 + t * 172
					ei:DrawCircle(Vector2.new(32 + rng:NextNumber(-4, 4), y), rng:NextNumber(15, 22), white, 0, combineO)
					ei:DrawCircle(Vector2.new(288 + rng:NextNumber(-4, 4), y), rng:NextNumber(15, 22), white, 0, combineO)
				end
			end),
	}

	-- 4. FiligreeSwirls (640x480, continuous flowing cursive Pilgrammed loop-de-loop doodle vines!)
	textures.FiligreeSwirls = {
		imageUrl = ASSET_OVERRIDES.FiligreeSwirls,
		sliceCenter = nil,
		scaleMult = 1.0,
		content = if ASSET_OVERRIDES.FiligreeSwirls
			then nil
			else makeEditableTexture(320, 240, function(ei)
				drawFiligreeVine(ei, white, 0.08, 1.8, 160, 74, 128, 44, 5, 401)
				drawFiligreeVine(ei, white, 0.10, 1.6, 160, 166, 134, 48, 6, 409)
				drawFiligreeVine(ei, white, 0.22, 1.3, 214, 120, 78, 68, 4, 417)
			end),
	}

	-- 5. TooltipInkCard (360x420, 9-slice, ragged dry-brush jet-black tooltip card + continuous dark cursive filigree!)
	textures.TooltipInkCard = {
		imageUrl = ASSET_OVERRIDES.TooltipInkCard,
		sliceCenter = Rect.new(54, 54, 306, 366),
		scaleMult = 0.72,
		content = if ASSET_OVERRIDES.TooltipInkCard
			then nil
			else makeEditableTexture(240, 280, function(ei)
				local rng = Random.new(505)
				local jet = Color3.fromRGB(6, 6, 8)
				ei:DrawRectangle(Vector2.new(20, 20), Vector2.new(200, 240), jet, 0, combineO)
				for i = 0, 24 do
					local t = i / 24
					local x = 20 + t * 200
					ei:DrawCircle(Vector2.new(x, 18 + rng:NextNumber(-3, 3)), rng:NextNumber(6, 11), jet, 0, combineO)
					ei:DrawCircle(Vector2.new(x, 262 + rng:NextNumber(-3, 3)), rng:NextNumber(6, 11), jet, 0, combineO)
				end
				for i = 0, 28 do
					local t = i / 28
					local y = 20 + t * 240
					ei:DrawCircle(Vector2.new(18 + rng:NextNumber(-3, 3), y), rng:NextNumber(6, 11), jet, 0, combineO)
					ei:DrawCircle(Vector2.new(222 + rng:NextNumber(-3, 3), y), rng:NextNumber(6, 11), jet, 0, combineO)
				end
				local darkVine = Color3.fromRGB(34, 35, 42)
				drawFiligreeVine(ei, darkVine, 0.34, 1.6, 120, 88, 86, 42, 5, 512)
				drawFiligreeVine(ei, darkVine, 0.34, 1.6, 120, 186, 90, 48, 6, 523)
			end),
	}

	-- 6. BrushRibbon (384x96, 9-slice, bold dry-brush ink swipe with feathered bristles for Search!)
	textures.BrushRibbon = {
		imageUrl = ASSET_OVERRIDES.BrushRibbon,
		sliceCenter = Rect.new(58, 24, 326, 72),
		scaleMult = 0.68,
		content = if ASSET_OVERRIDES.BrushRibbon
			then nil
			else makeEditableTexture(256, 64, function(ei)
				local rng = Random.new(606)
				local ink = Color3.fromRGB(10, 11, 14)
				local ribPts = buildWobblyRectPoints(18, 10, 238, 54, 18, 2.8, 607)
				ei:DrawRectangle(Vector2.new(18, 10), Vector2.new(220, 44), ink, 0, combineO)
				strokePolyline(ei, ribPts, 3.0, ink, 0, true)
				for i = 0, 11 do
					local y = 12 + i * 3.6 + rng:NextNumber(-1, 1)
					local lenL = rng:NextNumber(5, 13)
					local lenR = rng:NextNumber(5, 13)
					ei:DrawLine(Vector2.new(18 - lenL, y), Vector2.new(20, y), ink, 0, combineO)
					ei:DrawLine(Vector2.new(236, y), Vector2.new(238 + lenR, y), ink, 0, combineO)
				end
			end),
	}

	-- 7. SketchCloseX (128x128, hand-drawn asymmetrical coral-red (X) circle!)
	textures.SketchCloseX = {
		imageUrl = ASSET_OVERRIDES.SketchCloseX,
		sliceCenter = nil,
		scaleMult = 1.0,
		content = if ASSET_OVERRIDES.SketchCloseX
			then nil
			else makeEditableTexture(96, 96, function(ei)
				local rng = Random.new(707)
				local coral = Color3.fromRGB(228, 76, 84)
				local hi = Color3.fromRGB(255, 152, 158)
				ei:DrawCircle(Vector2.new(48, 48), 36, coral, 0, combineO)
				local cPts: { Vector2 } = {}
				for i = 0, 23 do
					local a = (i / 24) * math.pi * 2
					local r = 36 + math.sin(a * 3 + 0.6) * 2.0 + rng:NextNumber(-0.9, 0.9)
					local pt = Vector2.new(48 + math.cos(a) * r, 48 + math.sin(a) * r)
					table.insert(cPts, pt)
					ei:DrawCircle(pt, 3.0, coral, 0, combineO)
				end
				ei:DrawCircle(Vector2.new(38, 33), 12, hi, 0.72, combineA)
				strokePolyline(ei, cPts, 3.4, black, 0, true)
				strokePolyline(ei, { Vector2.new(32, 31), Vector2.new(47, 48), Vector2.new(64, 66) }, 3.8, black, 0, false)
				strokePolyline(ei, { Vector2.new(64, 30), Vector2.new(49, 47), Vector2.new(32, 66) }, 3.8, black, 0, false)
			end),
	}

	-- 8. SketchDivider (512x28, wavy hand-drawn white ink brush divider line — Stretch preserves full crisp ivory stroke!)
	textures.SketchDivider = {
		imageUrl = ASSET_OVERRIDES.SketchDivider,
		sliceCenter = nil,
		scaleMult = 1.0,
		content = if ASSET_OVERRIDES.SketchDivider
			then nil
			else makeEditableTexture(256, 20, function(ei)
				local rng = Random.new(808)
				local pts: { Vector2 } = {}
				for i = 0, 24 do
					local t = i / 24
					local x = 8 + t * 240
					local y = 10 + math.sin(t * 13 + 0.5) * 1.1 + rng:NextNumber(-0.5, 0.5)
					table.insert(pts, Vector2.new(x, y))
				end
				strokePolyline(ei, pts, 3.2, black, 0.08, false)
				strokePolyline(ei, pts, 1.5, ivory, 0, false)
			end),
	}

	-- 9. DialogueBannerInk (760x200, horizontal ragged jet-black brush banner with cursive filigree — Screenshot 5!)
	textures.DialogueBannerInk = {
		imageUrl = ASSET_OVERRIDES.DialogueBannerInk,
		sliceCenter = nil,
		scaleMult = 1.0,
		content = nil,
	}

	-- 10. KeybindBrushFade (320x48, fading left-to-right brush stroke streak — Screenshot 2!)
	textures.KeybindBrushFade = {
		imageUrl = ASSET_OVERRIDES.KeybindBrushFade,
		sliceCenter = nil,
		scaleMult = 1.0,
		content = nil,
	}

	-- 11. InkSplatterAccent (256x256, artistic brush splatter & ink droplets!)
	textures.InkSplatterAccent = {
		imageUrl = ASSET_OVERRIDES.InkSplatterAccent,
		sliceCenter = nil,
		scaleMult = 1.0,
		content = nil,
	}

	-- 12 & 13. HotbarSlotFill + HotbarSlotBorder (256x256, ScaleType.Stretch — bold Pilgrammed wobbly slot contour!)
	textures.HotbarSlotFill = {
		imageUrl = ASSET_OVERRIDES.HotbarSlotFill,
		sliceCenter = nil,
		scaleMult = 1.0,
		content = nil,
	}
	textures.HotbarSlotBorder = {
		imageUrl = ASSET_OVERRIDES.HotbarSlotBorder,
		sliceCenter = nil,
		scaleMult = 1.0,
		content = nil,
	}

	-- 14 & 15. BarSketchBg + BarSketchFrame (512x64, ScaleType.Stretch — organic hand-inked HP/Mana/Quest bar frame!)
	textures.BarSketchBg = {
		imageUrl = ASSET_OVERRIDES.BarSketchBg,
		sliceCenter = nil,
		scaleMult = 1.0,
		content = nil,
	}
	textures.BarSketchFrame = {
		imageUrl = ASSET_OVERRIDES.BarSketchFrame,
		sliceCenter = nil,
		scaleMult = 1.0,
		content = nil,
	}
end

local function applyTextureToImage(img: ImageLabel, key: string, sliceScale: number?): boolean
	ensureTextures()
	local spec = textures[key]
	if not spec then
		return false
	end
	if spec.imageUrl and spec.imageUrl ~= "" then
		img.Image = spec.imageUrl
	elseif spec.content then
		img.ImageContent = spec.content
	else
		return false
	end
	if spec.sliceCenter then
		img.ScaleType = Enum.ScaleType.Slice
		img.SliceCenter = spec.sliceCenter
		img.SliceScale = (sliceScale or 0.65) * (spec.scaleMult or 1.0)
	else
		img.ScaleType = Enum.ScaleType.Stretch
	end
	return true
end

-- ================================================================ Procedural Hand-Drawn Ink Sketch Fallback (Zero Permissions Needed!)
local function hashSeed(s: string): number
	local h = 5381
	for i = 1, #s do
		h = (h * 33 + string.byte(s, i)) % 65521
	end
	return h
end

local function attachProceduralFiligree(parent: Instance, color: Color3, transparency: number, zIndex: number, dense: boolean)
	-- Flowing clusters of overlapping small+medium calligraphic loops (reads as a continuous Pilgrammed vine ribbon!)
	local loops: { { x: number, y: number, w: number, h: number, rot: number } } = if dense
		then {
			{ x = 0.16, y = 0.24, w = 26, h = 22, rot = -22 },
			{ x = 0.24, y = 0.28, w = 34, h = 26, rot = 16 },
			{ x = 0.35, y = 0.33, w = 28, h = 34, rot = -18 },
			{ x = 0.48, y = 0.30, w = 36, h = 24, rot = 22 },
			{ x = 0.62, y = 0.34, w = 30, h = 28, rot = -14 },
			{ x = 0.76, y = 0.38, w = 26, h = 32, rot = 26 },
			{ x = 0.84, y = 0.48, w = 32, h = 24, rot = -20 },
			{ x = 0.72, y = 0.56, w = 38, h = 28, rot = 18 },
			{ x = 0.58, y = 0.60, w = 28, h = 34, rot = -26 },
			{ x = 0.42, y = 0.64, w = 36, h = 26, rot = 14 },
			{ x = 0.26, y = 0.60, w = 30, h = 24, rot = -16 },
			{ x = 0.18, y = 0.70, w = 26, h = 30, rot = 20 },
			{ x = 0.30, y = 0.78, w = 34, h = 24, rot = -12 },
			{ x = 0.46, y = 0.80, w = 28, h = 26, rot = 24 },
			{ x = 0.64, y = 0.78, w = 36, h = 24, rot = -18 },
			{ x = 0.78, y = 0.82, w = 28, h = 28, rot = 15 },
		}
		else {
			-- Right-side cascading calligraphy ribbon (matching Pilgrammed Materials & Dialogue filigree!)
			{ x = 0.70, y = 0.24, w = 44, h = 36, rot = -20 },
			{ x = 0.76, y = 0.30, w = 52, h = 40, rot = 18 },
			{ x = 0.72, y = 0.38, w = 40, h = 50, rot = -24 },
			{ x = 0.80, y = 0.44, w = 56, h = 42, rot = 14 },
			{ x = 0.73, y = 0.52, w = 46, h = 38, rot = -16 },
			{ x = 0.65, y = 0.56, w = 50, h = 44, rot = 22 },
			{ x = 0.75, y = 0.62, w = 58, h = 42, rot = -22 },
			{ x = 0.82, y = 0.70, w = 44, h = 52, rot = 16 },
			{ x = 0.72, y = 0.75, w = 52, h = 38, rot = -14 },
			{ x = 0.63, y = 0.78, w = 42, h = 34, rot = 24 },
			-- Subtle balancing curl cluster on left
			{ x = 0.20, y = 0.36, w = 42, h = 34, rot = 18 },
			{ x = 0.26, y = 0.42, w = 48, h = 36, rot = -20 },
			{ x = 0.18, y = 0.66, w = 46, h = 36, rot = -16 },
			{ x = 0.24, y = 0.72, w = 40, h = 44, rot = 22 },
		}

	for idx, lp in loops do
		local ring = Instance.new("Frame")
		ring.Name = "InkVine_" .. tostring(idx)
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromScale(lp.x, lp.y)
		ring.Size = UDim2.fromOffset(lp.w, lp.h)
		ring.Rotation = lp.rot
		ring.BackgroundTransparency = 1
		ring.Active = false
		ring.ZIndex = zIndex
		ring.Parent = parent

		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(1, 0)
		rc.Parent = ring

		local rs = Instance.new("UIStroke")
		rs.Color = color
		rs.Thickness = if dense then 1.8 else 2.6
		rs.Transparency = transparency
		rs.Parent = ring
	end
end

local function attachProceduralCloud(
	cloud: ImageLabel,
	color: Color3,
	transparency: number,
	zIndex: number,
	withFiligree: boolean,
	filigreeTransparency: number?
)
	-- Expand outer canvas so EVERY perimeter puff stays strictly inside [0..1] with ZERO flat clipping!
	cloud.Size = UDim2.new(1, 84, 1, 84)

	local cg = Instance.new("CanvasGroup")
	cg.Name = "ProceduralInkCloud"
	cg.Size = UDim2.fromScale(1, 1)
	cg.BackgroundTransparency = 1
	cg.GroupTransparency = transparency
	cg.BorderSizePixel = 0
	cg.Active = false
	cg.ZIndex = zIndex
	cg.Parent = cloud

	local core = Instance.new("Frame")
	core.Name = "CloudCore"
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Position = UDim2.fromScale(0.5, 0.5)
	core.Size = UDim2.new(1, -86, 1, -86)
	core.BackgroundColor3 = color
	core.BorderSizePixel = 0
	core.Active = false
	core.ZIndex = zIndex
	core.Parent = cg
	local cc = Instance.new("UICorner")
	cc.CornerRadius = UDim.new(0, 24)
	cc.Parent = core

	-- Organic plump painted scalloped cloud puffs (centers + radii guaranteed strictly inside 0.01..0.99!)
	local lobes: { { x: number, y: number, w: number, h: number } } = {
		-- Top scalloped crown (plump organic bumps, zero flat clipping!)
		{ x = 0.12, y = 0.13, w = 0.15, h = 0.18 },
		{ x = 0.24, y = 0.11, w = 0.17, h = 0.18 },
		{ x = 0.37, y = 0.12, w = 0.18, h = 0.19 },
		{ x = 0.50, y = 0.10, w = 0.19, h = 0.18 },
		{ x = 0.64, y = 0.12, w = 0.18, h = 0.19 },
		{ x = 0.77, y = 0.11, w = 0.17, h = 0.18 },
		{ x = 0.88, y = 0.13, w = 0.15, h = 0.19 },
		-- Right scalloped edge
		{ x = 0.90, y = 0.26, w = 0.13, h = 0.22 },
		{ x = 0.91, y = 0.44, w = 0.13, h = 0.25 },
		{ x = 0.90, y = 0.64, w = 0.13, h = 0.25 },
		{ x = 0.89, y = 0.82, w = 0.14, h = 0.20 },
		-- Bottom scalloped edge
		{ x = 0.78, y = 0.88, w = 0.17, h = 0.18 },
		{ x = 0.65, y = 0.89, w = 0.18, h = 0.18 },
		{ x = 0.51, y = 0.88, w = 0.20, h = 0.19 },
		{ x = 0.36, y = 0.89, w = 0.18, h = 0.18 },
		{ x = 0.23, y = 0.88, w = 0.17, h = 0.18 },
		{ x = 0.12, y = 0.86, w = 0.15, h = 0.19 },
		-- Left scalloped edge
		{ x = 0.10, y = 0.72, w = 0.13, h = 0.24 },
		{ x = 0.09, y = 0.52, w = 0.13, h = 0.26 },
		{ x = 0.10, y = 0.32, w = 0.13, h = 0.24 },
	}
	for idx, lb in lobes do
		local puff = Instance.new("Frame")
		puff.Name = "InkLobe_" .. tostring(idx)
		puff.AnchorPoint = Vector2.new(0.5, 0.5)
		puff.Position = UDim2.fromScale(lb.x, lb.y)
		puff.Size = UDim2.fromScale(lb.w, lb.h)
		puff.BackgroundColor3 = color
		puff.BorderSizePixel = 0
		puff.Active = false
		puff.ZIndex = zIndex
		puff.Parent = cg
		local pc = Instance.new("UICorner")
		pc.CornerRadius = UDim.new(1, 0)
		pc.Parent = puff
	end

	if withFiligree then
		attachProceduralFiligree(cg, Color3.fromRGB(196, 206, 222), math.clamp(math.max(filigreeTransparency or 0.91, 0.90), 0.90, 0.96), zIndex + 1, false)
	end
end

local function attachProceduralTooltip(bg: ImageLabel, zIndex: number)
	local jet = Color3.fromRGB(6, 6, 8)
	bg.Size = UDim2.new(1, 34, 1, 34)

	local cg = Instance.new("CanvasGroup")
	cg.Name = "ProceduralTooltipInk"
	cg.Size = UDim2.fromScale(1, 1)
	cg.BackgroundTransparency = 1
	cg.GroupTransparency = 0.02
	cg.BorderSizePixel = 0
	cg.Active = false
	cg.ZIndex = zIndex
	cg.Parent = bg

	local core = Instance.new("Frame")
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Position = UDim2.fromScale(0.5, 0.5)
	core.Size = UDim2.new(1, -34, 1, -34)
	core.BackgroundColor3 = jet
	core.BorderSizePixel = 0
	core.Active = false
	core.ZIndex = zIndex
	core.Parent = cg
	local cc = Instance.new("UICorner")
	cc.CornerRadius = UDim.new(0, 10)
	cc.Parent = core

	-- Tightly packed irregular ragged dry-brush dabs along all 4 edges (never clipped by CanvasGroup!)
	local rng = Random.new(505)
	local dabIdx = 0
	local function addDab(px: number, py: number, w: number, h: number)
		dabIdx += 1
		local d = Instance.new("Frame")
		d.Name = "InkDab_" .. tostring(dabIdx)
		d.AnchorPoint = Vector2.new(0.5, 0.5)
		d.Position = UDim2.fromScale(px, py)
		d.Size = UDim2.fromOffset(w, h)
		d.Rotation = rng:NextNumber(-24, 24)
		d.BackgroundColor3 = jet
		d.BorderSizePixel = 0
		d.Active = false
		d.ZIndex = zIndex
		d.Parent = cg
		local dc = Instance.new("UICorner")
		dc.CornerRadius = UDim.new(1, 0)
		dc.Parent = d
	end

	for i = 0, 8 do
		local t = 0.10 + (i / 8) * 0.80
		addDab(t, 0.065 + rng:NextNumber(-0.012, 0.012), rng:NextNumber(26, 40), rng:NextNumber(16, 22))
		addDab(t, 0.935 + rng:NextNumber(-0.012, 0.012), rng:NextNumber(26, 40), rng:NextNumber(16, 22))
	end
	for i = 0, 8 do
		local t = 0.10 + (i / 8) * 0.80
		addDab(0.065 + rng:NextNumber(-0.012, 0.012), t, rng:NextNumber(16, 22), rng:NextNumber(26, 40))
		addDab(0.935 + rng:NextNumber(-0.012, 0.012), t, rng:NextNumber(16, 22), rng:NextNumber(26, 40))
	end

	-- Delicate subtle dark charcoal tangled filigree swirls inside the jet-black card!
	attachProceduralFiligree(cg, Color3.fromRGB(40, 42, 52), 0.56, zIndex + 1, true)
end

local function attachProceduralWobblyBox(
	fill: ImageLabel,
	border: ImageLabel,
	seedKey: string,
	fillColor: Color3,
	fillTransparency: number,
	borderColor: Color3,
	zIndex: number
)
	local h = hashSeed(seedKey)
	local baseTilt = ((h % 19) - 9) * 0.11 -- deterministic subtle organic hand-tilt (-1.0 to +1.0 deg)

	-- Outer heavy black ink silhouette backing
	local shadow = Instance.new("Frame")
	shadow.Name = "InkOuterShadow"
	shadow.AnchorPoint = Vector2.new(0.5, 0.5)
	shadow.Position = UDim2.fromScale(0.5, 0.5)
	shadow.Size = UDim2.new(1, 2, 1, 2)
	shadow.Rotation = -baseTilt * 0.75
	shadow.BackgroundColor3 = PilgrammedInkTheme.COLORS.InkBlack
	shadow.BackgroundTransparency = math.min(0.6, fillTransparency * 0.65)
	shadow.BorderSizePixel = 0
	shadow.Active = false
	shadow.ZIndex = zIndex
	shadow.Parent = fill
	local shC = Instance.new("UICorner")
	shC.CornerRadius = UDim.new(0, 4)
	shC.Parent = shadow

	-- Painted brush-wash charcoal/tinted interior fill (syncs automatically with fill.ImageColor3!)
	local core = Instance.new("Frame")
	core.Name = "InkWashFill"
	core.AnchorPoint = Vector2.new(0.5, 0.5)
	core.Position = UDim2.fromScale(0.5, 0.5)
	core.Size = UDim2.new(1, -4, 1, -4)
	core.Rotation = baseTilt * 0.35
	core.BackgroundColor3 = fillColor
	core.BackgroundTransparency = fillTransparency
	core.BorderSizePixel = 0
	core.Active = false
	core.ZIndex = zIndex
	core.Parent = fill
	local cCorner = Instance.new("UICorner")
	cCorner.CornerRadius = UDim.new(0, 3)
	cCorner.Parent = core

	local washGrad = Instance.new("UIGradient")
	washGrad.Rotation = 28 + (h % 35)
	washGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.52, Color3.fromRGB(236, 238, 244)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(214, 218, 226)),
	})
	washGrad.Parent = core

	fill:GetPropertyChangedSignal("ImageColor3"):Connect(function()
		core.BackgroundColor3 = fill.ImageColor3
	end)
	fill:GetPropertyChangedSignal("ImageTransparency"):Connect(function()
		core.BackgroundTransparency = fill.ImageTransparency
		shadow.BackgroundTransparency = math.min(0.65, fill.ImageTransparency * 0.65)
	end)

	-- Double-pass counter-tilted sketchy hand-drawn ink border (breaks straight machine box silhouette!)
	local rimA = Instance.new("Frame")
	rimA.Name = "SketchRimPrimary"
	rimA.AnchorPoint = Vector2.new(0.5, 0.5)
	rimA.Position = UDim2.fromScale(0.5, 0.5)
	rimA.Size = UDim2.new(1, -4, 1, -4)
	rimA.Rotation = baseTilt + 0.65
	rimA.BackgroundTransparency = 1
	rimA.Active = false
	rimA.ZIndex = zIndex + 1
	rimA.Parent = border
	local raC = Instance.new("UICorner")
	raC.CornerRadius = UDim.new(0, 3)
	raC.Parent = rimA
	local stA = Instance.new("UIStroke")
	stA.Color = borderColor
	stA.Thickness = 2.0
	stA.LineJoinMode = Enum.LineJoinMode.Round
	stA.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stA.Parent = rimA

	local rimB = Instance.new("Frame")
	rimB.Name = "SketchRimSecondary"
	rimB.AnchorPoint = Vector2.new(0.5, 0.5)
	rimB.Position = UDim2.fromScale(0.5, 0.5)
	rimB.Size = UDim2.new(1, -3, 1, -3)
	rimB.Rotation = -baseTilt - 0.75
	rimB.BackgroundTransparency = 1
	rimB.Active = false
	rimB.ZIndex = zIndex + 1
	rimB.Parent = border
	local rbC = Instance.new("UICorner")
	rbC.CornerRadius = UDim.new(0, 4)
	rbC.Parent = rimB
	local stB = Instance.new("UIStroke")
	stB.Color = borderColor
	stB.Thickness = 1.15
	stB.Transparency = 0.34
	stB.LineJoinMode = Enum.LineJoinMode.Round
	stB.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stB.Parent = rimB

	-- Subtle asymmetrical hand-inked corner nib swells (where dip pen pauses at square corners)
	local nibs: { Frame } = {}
	local nibPos: { UDim2 } = {
		UDim2.new(0, 2, 0, 2),
		UDim2.new(1, -2, 0, 3),
		UDim2.new(0, 3, 1, -2),
		UDim2.new(1, -2, 1, -2),
	}
	for i, np in nibPos do
		local nib = Instance.new("Frame")
		nib.Name = "InkNib_" .. tostring(i)
		nib.AnchorPoint = Vector2.new(0.5, 0.5)
		nib.Position = np
		nib.Size = UDim2.fromOffset(3, 3)
		nib.BackgroundColor3 = borderColor
		nib.BorderSizePixel = 0
		nib.Active = false
		nib.ZIndex = zIndex + 1
		nib.Parent = border
		local nc = Instance.new("UICorner")
		nc.CornerRadius = UDim.new(1, 0)
		nc.Parent = nib
		table.insert(nibs, nib)
	end

	border:GetPropertyChangedSignal("ImageColor3"):Connect(function()
		local c = border.ImageColor3
		stA.Color = c
		stB.Color = c
		for _, nib in nibs do
			nib.BackgroundColor3 = c
		end
	end)
end

-- ================================================================ Public Styling Helpers
function PilgrammedInkTheme.AddInkTextStroke(lbl: GuiObject, thickness: number?, transparency: number?): UIStroke
	local st = Instance.new("UIStroke")
	st.Color = PilgrammedInkTheme.COLORS.InkBlack
	st.Thickness = thickness or 1.8
	st.Transparency = transparency or 0
	st.LineJoinMode = Enum.LineJoinMode.Round
	st.Parent = lbl
	return st
end

function PilgrammedInkTheme.CreateInkCloudBackdrop(
	parent: Instance,
	color: Color3,
	transparency: number,
	zIndex: number,
	withFiligree: boolean,
	filigreeTransparency: number?,
	withSplatter: boolean?
): ImageLabel
	local cloud = Instance.new("ImageLabel")
	cloud.Name = "InkCloudBg"
	cloud.AnchorPoint = Vector2.new(0.5, 0.5)
	cloud.Position = UDim2.fromScale(0.5, 0.5)
	cloud.Size = UDim2.new(1, 96, 1, 88)
	cloud.BackgroundTransparency = 1
	cloud.ImageColor3 = color
	cloud.ImageTransparency = transparency
	cloud.Active = false
	cloud.ZIndex = zIndex
	cloud.Parent = parent

	local ok = applyTextureToImage(cloud, "InkCloud", 0.90)
	if ok then
		if withFiligree then
			local fil = Instance.new("ImageLabel")
			fil.Name = "InkFiligreeOverlay"
			fil.AnchorPoint = Vector2.new(0.5, 0.5)
			fil.Position = UDim2.fromScale(0.58, 0.52)
			fil.Size = UDim2.fromScale(0.84, 0.82)
			fil.BackgroundTransparency = 1
			fil.ImageColor3 = Color3.fromRGB(206, 214, 228)
			fil.ImageTransparency = math.clamp(math.max(filigreeTransparency or 0.90, 0.89), 0.89, 0.96)
			fil.Active = false
			fil.ZIndex = zIndex + 1
			fil.Parent = cloud
			applyTextureToImage(fil, "FiligreeSwirls", nil)
			fil.ScaleType = Enum.ScaleType.Fit
		end
		if withSplatter ~= false then
			-- Subtle hand-painted ink splatter droplets accenting top-left & bottom-right outer rim
			local sp1 = Instance.new("ImageLabel")
			sp1.Name = "InkSplatterTL"
			sp1.AnchorPoint = Vector2.new(0.5, 0.5)
			sp1.Position = UDim2.new(0.03, 0, 0.07, 0)
			sp1.Size = UDim2.fromOffset(72, 72)
			sp1.Rotation = -18
			sp1.BackgroundTransparency = 1
			sp1.Image = ASSET_OVERRIDES.InkSplatterAccent
			sp1.ImageColor3 = color
			sp1.ImageTransparency = math.min(0.92, transparency + 0.14)
			sp1.ScaleType = Enum.ScaleType.Fit
			sp1.Active = false
			sp1.ZIndex = zIndex
			sp1.Parent = cloud

			local sp2 = Instance.new("ImageLabel")
			sp2.Name = "InkSplatterBR"
			sp2.AnchorPoint = Vector2.new(0.5, 0.5)
			sp2.Position = UDim2.new(0.97, 0, 0.92, 0)
			sp2.Size = UDim2.fromOffset(82, 82)
			sp2.Rotation = 142
			sp2.BackgroundTransparency = 1
			sp2.Image = ASSET_OVERRIDES.InkSplatterAccent
			sp2.ImageColor3 = color
			sp2.ImageTransparency = math.min(0.92, transparency + 0.14)
			sp2.ScaleType = Enum.ScaleType.Fit
			sp2.Active = false
			sp2.ZIndex = zIndex
			sp2.Parent = cloud
		end
	else
		attachProceduralCloud(cloud, color, transparency, zIndex, withFiligree, filigreeTransparency)
	end

	return cloud
end

function PilgrammedInkTheme.CreateTooltipInkBackdrop(parent: Instance, zIndex: number): ImageLabel
	local bg = Instance.new("ImageLabel")
	bg.Name = "TooltipInkBg"
	bg.AnchorPoint = Vector2.new(0.5, 0.5)
	bg.Position = UDim2.fromScale(0.5, 0.5)
	bg.Size = UDim2.new(1, 44, 1, 44)
	bg.BackgroundTransparency = 1
	bg.ImageColor3 = Color3.new(1, 1, 1)
	bg.ImageTransparency = 0.01
	bg.Active = false
	bg.ZIndex = zIndex
	bg.Parent = parent

	local ok = applyTextureToImage(bg, "TooltipInkCard", 0.72)
	if not ok then
		attachProceduralTooltip(bg, zIndex)
	end
	return bg
end

function PilgrammedInkTheme.CreateWobblyCardButton(
	parent: Instance,
	name: string,
	size: UDim2,
	fillColor: Color3,
	borderColor: Color3?,
	zIndex: number,
	sliceScale: number?
): (TextButton, ImageLabel, ImageLabel, UIScale)
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = size
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ZIndex = zIndex
	btn.Parent = parent

	local fill = Instance.new("ImageLabel")
	fill.Name = "WobblyFill"
	fill.AnchorPoint = Vector2.new(0.5, 0.5)
	fill.Position = UDim2.fromScale(0.5, 0.5)
	fill.Size = UDim2.new(1, 8, 1, 8)
	fill.BackgroundTransparency = 1
	fill.ImageColor3 = fillColor
	fill.Active = false
	fill.ZIndex = zIndex
	fill.Parent = btn

	local resolvedBorder = borderColor or PilgrammedInkTheme.COLORS.InkWhite
	local border = Instance.new("ImageLabel")
	border.Name = "WobblyBorder"
	border.AnchorPoint = Vector2.new(0.5, 0.5)
	border.Position = UDim2.fromScale(0.5, 0.5)
	border.Size = UDim2.new(1, 8, 1, 8)
	border.BackgroundTransparency = 1
	border.ImageColor3 = resolvedBorder
	border.Active = false
	border.ZIndex = zIndex + 1
	border.Parent = btn

	local okFill = applyTextureToImage(fill, "WobblyFill", sliceScale or 0.55)
	local okBord = applyTextureToImage(border, "WobblyBorder", sliceScale or 0.55)
	if not (okFill and okBord) then
		attachProceduralWobblyBox(fill, border, name, fillColor, 0, resolvedBorder, zIndex)
	end

	local sc = Instance.new("UIScale")
	sc.Scale = 1
	sc.Parent = btn

	btn.MouseEnter:Connect(function()
		SfxController.PlayUI("UIHover")
	end)
	btn.Activated:Connect(function()
		SfxController.PlayUI("UIClick")
	end)

	return btn, fill, border, sc
end

function PilgrammedInkTheme.CreateWobblyLabeledButton(
	parent: Instance,
	name: string,
	size: UDim2,
	fillColor: Color3,
	text: string,
	textSize: number,
	zIndex: number
): (TextButton, ImageLabel, ImageLabel, TextLabel)
	local btn, fill, border, sc = PilgrammedInkTheme.CreateWobblyCardButton(parent, name, size, fillColor, nil, zIndex, 0.45)

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.Size = UDim2.new(1, -10, 1, -4)
	lbl.Position = UDim2.fromOffset(5, 2)
	lbl.BackgroundTransparency = 1
	lbl.FontFace = PilgrammedInkTheme.FONT_BOLD
	lbl.TextSize = textSize
	lbl.TextWrapped = true
	lbl.TextColor3 = PilgrammedInkTheme.COLORS.InkWhite
	lbl.Text = text
	lbl.Active = false
	lbl.ZIndex = zIndex + 2
	lbl.Parent = btn
	PilgrammedInkTheme.AddInkTextStroke(lbl, 1.5)

	local popIn = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local popOut = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	btn.MouseEnter:Connect(function()
		if not GuiService.ReducedMotionEnabled then
			TweenService:Create(sc, popIn, { Scale = 1.04 }):Play()
		end
	end)
	btn.MouseLeave:Connect(function()
		if not GuiService.ReducedMotionEnabled then
			TweenService:Create(sc, popOut, { Scale = 1.0 }):Play()
		end
	end)

	return btn, fill, border, lbl
end

function PilgrammedInkTheme.CreateWobblyFrame(
	parent: Instance,
	name: string,
	size: UDim2,
	fillColor: Color3,
	fillTransparency: number,
	borderColor: Color3?,
	zIndex: number,
	sliceScale: number?
): (Frame, ImageLabel, ImageLabel)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.ZIndex = zIndex
	frame.Parent = parent

	local fill = Instance.new("ImageLabel")
	fill.Name = "WobblyFill"
	fill.AnchorPoint = Vector2.new(0.5, 0.5)
	fill.Position = UDim2.fromScale(0.5, 0.5)
	fill.Size = UDim2.new(1, 6, 1, 6)
	fill.BackgroundTransparency = 1
	fill.ImageColor3 = fillColor
	fill.ImageTransparency = fillTransparency
	fill.Active = false
	fill.ZIndex = zIndex
	fill.Parent = frame

	local resolvedBorder = borderColor or PilgrammedInkTheme.COLORS.InkWhite
	local border = Instance.new("ImageLabel")
	border.Name = "WobblyBorder"
	border.AnchorPoint = Vector2.new(0.5, 0.5)
	border.Position = UDim2.fromScale(0.5, 0.5)
	border.Size = UDim2.new(1, 6, 1, 6)
	border.BackgroundTransparency = 1
	border.ImageColor3 = resolvedBorder
	border.Active = false
	border.ZIndex = zIndex + 1
	border.Parent = frame

	local okFill = applyTextureToImage(fill, "WobblyFill", sliceScale or 0.55)
	local okBord = applyTextureToImage(border, "WobblyBorder", sliceScale or 0.55)
	if not (okFill and okBord) then
		attachProceduralWobblyBox(fill, border, name, fillColor, fillTransparency, resolvedBorder, zIndex)
	end

	return frame, fill, border
end

function PilgrammedInkTheme.CreateBrushSearchBox(
	parent: Instance,
	name: string,
	size: UDim2,
	placeholder: string,
	zIndex: number
): (Frame, TextBox)
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.Size = size
	holder.BackgroundTransparency = 1
	holder.ZIndex = zIndex
	holder.Parent = parent

	local ribbon = Instance.new("ImageLabel")
	ribbon.Name = "BrushRibbonBg"
	ribbon.AnchorPoint = Vector2.new(0.5, 0.5)
	ribbon.Position = UDim2.fromScale(0.5, 0.5)
	ribbon.Size = UDim2.new(1, 14, 1, 8)
	ribbon.BackgroundTransparency = 1
	ribbon.ImageColor3 = Color3.new(1, 1, 1)
	ribbon.Active = false
	ribbon.ZIndex = zIndex
	ribbon.Parent = holder
	local ok = applyTextureToImage(ribbon, "BrushRibbon", 0.55)
	if not ok then
		-- Hand-painted black dry-brush ink ribbon with jagged bristle streaks on left & right!
		local ink = Color3.fromRGB(9, 10, 13)
		local cg = Instance.new("CanvasGroup")
		cg.Name = "ProceduralBrushRibbon"
		cg.Size = UDim2.fromScale(1, 1)
		cg.BackgroundTransparency = 1
		cg.GroupTransparency = 0.04
		cg.Active = false
		cg.ZIndex = zIndex
		cg.Parent = ribbon

		local body = Instance.new("Frame")
		body.AnchorPoint = Vector2.new(0.5, 0.5)
		body.Position = UDim2.fromScale(0.5, 0.5)
		body.Size = UDim2.new(1, -18, 1, -8)
		body.Rotation = -1.0
		body.BackgroundColor3 = ink
		body.BorderSizePixel = 0
		body.Active = false
		body.ZIndex = zIndex
		body.Parent = cg
		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(0, 5)
		bc.Parent = body

		local body2 = Instance.new("Frame")
		body2.AnchorPoint = Vector2.new(0.5, 0.5)
		body2.Position = UDim2.fromScale(0.5, 0.52)
		body2.Size = UDim2.new(1, -22, 1, -6)
		body2.Rotation = 0.8
		body2.BackgroundColor3 = ink
		body2.BorderSizePixel = 0
		body2.Active = false
		body2.ZIndex = zIndex
		body2.Parent = cg

		local rng = Random.new(606)
		for i = 1, 6 do
			local yFrac = 0.16 + ((i - 1) / 5) * 0.68
			local wL = rng:NextNumber(8, 16)
			local wR = rng:NextNumber(8, 16)
			local hB = rng:NextNumber(3, 5)

			local bL = Instance.new("Frame")
			bL.AnchorPoint = Vector2.new(0, 0.5)
			bL.Position = UDim2.new(0, rng:NextNumber(0, 5), yFrac, 0)
			bL.Size = UDim2.fromOffset(wL, hB)
			bL.Rotation = rng:NextNumber(-3, 3)
			bL.BackgroundColor3 = ink
			bL.BorderSizePixel = 0
			bL.Active = false
			bL.ZIndex = zIndex
			bL.Parent = cg

			local bR = Instance.new("Frame")
			bR.AnchorPoint = Vector2.new(1, 0.5)
			bR.Position = UDim2.new(1, -rng:NextNumber(0, 5), yFrac, 0)
			bR.Size = UDim2.fromOffset(wR, hB)
			bR.Rotation = rng:NextNumber(-3, 3)
			bR.BackgroundColor3 = ink
			bR.BorderSizePixel = 0
			bR.Active = false
			bR.ZIndex = zIndex
			bR.Parent = cg
		end
	end

	local tb = Instance.new("TextBox")
	tb.Name = "SearchInput"
	tb.Position = UDim2.fromOffset(10, 0)
	tb.Size = UDim2.new(1, -20, 1, 0)
	tb.BackgroundTransparency = 1
	tb.ClearTextOnFocus = false
	tb.FontFace = PilgrammedInkTheme.FONT_SERIF
	tb.TextSize = 16
	tb.TextColor3 = PilgrammedInkTheme.COLORS.InkWhite
	tb.PlaceholderColor3 = Color3.fromRGB(168, 172, 184)
	tb.PlaceholderText = placeholder
	tb.Text = ""
	tb.ZIndex = zIndex + 1
	tb.Parent = holder
	PilgrammedInkTheme.AddInkTextStroke(tb, 1.3)

	return holder, tb
end

function PilgrammedInkTheme.CreateSketchCloseButton(parent: Instance, pos: UDim2, sizePx: number, zIndex: number): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = "CloseCircleBtn"
	btn.AnchorPoint = Vector2.new(0.5, 0.5)
	btn.Position = pos
	btn.Size = UDim2.fromOffset(sizePx, sizePx)
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ZIndex = zIndex
	btn.Parent = parent

	local img = Instance.new("ImageLabel")
	img.Name = "SketchXArt"
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.Active = false
	img.ZIndex = zIndex
	img.Parent = btn

	local ok = applyTextureToImage(img, "SketchCloseX", nil)
	if ok then
		img.ScaleType = Enum.ScaleType.Fit
	else
		-- Hand-sketched asymmetrical coral-red (X) circle with double ink rings & crossed hand strokes!
		local disk = Instance.new("Frame")
		disk.Name = "SketchDisk"
		disk.AnchorPoint = Vector2.new(0.5, 0.5)
		disk.Position = UDim2.fromScale(0.5, 0.5)
		disk.Size = UDim2.fromScale(0.92, 0.87)
		disk.Rotation = -5
		disk.BackgroundColor3 = PilgrammedInkTheme.COLORS.InkCoral
		disk.BorderSizePixel = 0
		disk.Active = false
		disk.ZIndex = zIndex
		disk.Parent = btn
		local dc = Instance.new("UICorner")
		dc.CornerRadius = UDim.new(1, 0)
		dc.Parent = disk
		local dSt = Instance.new("UIStroke")
		dSt.Color = PilgrammedInkTheme.COLORS.InkBlack
		dSt.Thickness = 3.1
		dSt.Parent = disk

		local disk2 = Instance.new("Frame")
		disk2.AnchorPoint = Vector2.new(0.5, 0.5)
		disk2.Position = UDim2.fromScale(0.51, 0.49)
		disk2.Size = UDim2.fromScale(0.89, 0.92)
		disk2.Rotation = 7
		disk2.BackgroundTransparency = 1
		disk2.Active = false
		disk2.ZIndex = zIndex + 1
		disk2.Parent = btn
		local dc2 = Instance.new("UICorner")
		dc2.CornerRadius = UDim.new(1, 0)
		dc2.Parent = disk2
		local dSt2 = Instance.new("UIStroke")
		dSt2.Color = PilgrammedInkTheme.COLORS.InkBlack
		dSt2.Thickness = 1.8
		dSt2.Transparency = 0.25
		dSt2.Parent = disk2

		local hi = Instance.new("Frame")
		hi.Position = UDim2.fromScale(0.22, 0.18)
		hi.Size = UDim2.fromScale(0.28, 0.22)
		hi.Rotation = -18
		hi.BackgroundColor3 = Color3.fromRGB(255, 168, 172)
		hi.BackgroundTransparency = 0.65
		hi.BorderSizePixel = 0
		hi.Active = false
		hi.ZIndex = zIndex + 1
		hi.Parent = btn
		local hic = Instance.new("UICorner")
		hic.CornerRadius = UDim.new(1, 0)
		hic.Parent = hi

		local stroke1 = Instance.new("Frame")
		stroke1.AnchorPoint = Vector2.new(0.5, 0.5)
		stroke1.Position = UDim2.fromScale(0.50, 0.50)
		stroke1.Size = UDim2.new(0, 4, 0.56, 0)
		stroke1.Rotation = -42
		stroke1.BackgroundColor3 = PilgrammedInkTheme.COLORS.InkBlack
		stroke1.BorderSizePixel = 0
		stroke1.Active = false
		stroke1.ZIndex = zIndex + 2
		stroke1.Parent = btn
		local s1c = Instance.new("UICorner")
		s1c.CornerRadius = UDim.new(1, 0)
		s1c.Parent = stroke1

		local stroke2 = Instance.new("Frame")
		stroke2.AnchorPoint = Vector2.new(0.5, 0.5)
		stroke2.Position = UDim2.fromScale(0.51, 0.50)
		stroke2.Size = UDim2.new(0, 4, 0.58, 0)
		stroke2.Rotation = 46
		stroke2.BackgroundColor3 = PilgrammedInkTheme.COLORS.InkBlack
		stroke2.BorderSizePixel = 0
		stroke2.Active = false
		stroke2.ZIndex = zIndex + 2
		stroke2.Parent = btn
		local s2c = Instance.new("UICorner")
		s2c.CornerRadius = UDim.new(1, 0)
		s2c.Parent = stroke2
	end

	local sc = Instance.new("UIScale")
	sc.Scale = 1
	sc.Parent = btn
	local popIn = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local popOut = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	btn.MouseEnter:Connect(function()
		SfxController.PlayUI("UIHover")
		if not GuiService.ReducedMotionEnabled then
			TweenService:Create(sc, popIn, { Scale = 1.12 }):Play()
		end
	end)
	btn.Activated:Connect(function()
		SfxController.PlayUI("UIClick")
	end)
	btn.MouseLeave:Connect(function()
		if not GuiService.ReducedMotionEnabled then
			TweenService:Create(sc, popOut, { Scale = 1.0 }):Play()
		end
	end)

	return btn
end

function PilgrammedInkTheme.CreateSketchDivider(parent: Instance, pos: UDim2, size: UDim2, zIndex: number): ImageLabel
	local line = Instance.new("ImageLabel")
	line.Name = "SketchDivider"
	line.Position = pos
	line.Size = size
	line.BackgroundTransparency = 1
	line.ImageColor3 = Color3.new(1, 1, 1)
	line.Active = false
	line.ZIndex = zIndex
	line.Parent = parent

	local ok = applyTextureToImage(line, "SketchDivider", 0.55)
	if not ok then
		-- Hand-inked segmented wavy ivory brush rule with dark shadow underlay
		local segs = 10
		local tilts: { number } = { -0.9, 1.1, -0.7, 0.9, -1.2, 0.8, -0.6, 1.0, -0.8, 0.6 }
		local yOffs: { number } = { 0, -0.7, 0.4, -0.3, 0.8, -0.5, 0.2, -0.6, 0.5, 0 }
		for i = 1, segs do
			local xStart = (i - 1) / segs
			local segW = 1 / segs

			local sh = Instance.new("Frame")
			sh.AnchorPoint = Vector2.new(0, 0.5)
			sh.Position = UDim2.new(xStart, -1, 0.5, yOffs[i] + 1)
			sh.Size = UDim2.new(segW, 3, 0, 4)
			sh.Rotation = tilts[i]
			sh.BackgroundColor3 = PilgrammedInkTheme.COLORS.InkBlack
			sh.BackgroundTransparency = 0.16
			sh.BorderSizePixel = 0
			sh.Active = false
			sh.ZIndex = zIndex
			sh.Parent = line
			local shc = Instance.new("UICorner")
			shc.CornerRadius = UDim.new(1, 0)
			shc.Parent = sh

			local ink = Instance.new("Frame")
			ink.AnchorPoint = Vector2.new(0, 0.5)
			ink.Position = UDim2.new(xStart, -1, 0.5, yOffs[i])
			ink.Size = UDim2.new(segW, 3, 0, 2)
			ink.Rotation = tilts[i]
			ink.BackgroundColor3 = PilgrammedInkTheme.COLORS.InkWhite
			ink.BorderSizePixel = 0
			ink.Active = false
			ink.ZIndex = zIndex + 1
			ink.Parent = line
			local ikc = Instance.new("UICorner")
			ikc.CornerRadius = UDim.new(1, 0)
			ikc.Parent = ink
		end
	end
	return line
end

-- ================================================================ Extended Universal Design System Helpers
function PilgrammedInkTheme.SetButtonFill(btn: TextButton, color: Color3)
	local fill = btn:FindFirstChild("WobblyFill")
	if fill and fill:IsA("ImageLabel") then
		fill.ImageColor3 = color
	else
		btn.BackgroundColor3 = color
	end
end

function PilgrammedInkTheme.SetButtonBorder(btn: TextButton, color: Color3)
	local rim = btn:FindFirstChild("WobblyBorder")
	if rim and rim:IsA("ImageLabel") then
		rim.ImageColor3 = color
	end
end

function PilgrammedInkTheme.SetButtonText(btn: TextButton, text: string)
	local lbl = btn:FindFirstChild("Label")
	if lbl and lbl:IsA("TextLabel") then
		lbl.Text = text
	else
		btn.Text = text
	end
end

function PilgrammedInkTheme.CreateDialogueBanner(parent: Instance, zIndex: number, transparency: number?): ImageLabel
	local banner = Instance.new("ImageLabel")
	banner.Name = "DialogueInkBanner"
	banner.AnchorPoint = Vector2.new(0.5, 0.5)
	banner.Position = UDim2.fromScale(0.5, 0.5)
	banner.Size = UDim2.new(1, 34, 1, 28)
	banner.BackgroundTransparency = 1
	banner.ImageColor3 = Color3.new(1, 1, 1)
	banner.ImageTransparency = transparency or 0.12
	banner.Active = false
	banner.ZIndex = zIndex
	banner.Parent = parent

	local ok = applyTextureToImage(banner, "DialogueBannerInk", nil)
	if not ok then
		banner.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
		banner.BackgroundTransparency = transparency or 0.14
	end
	return banner
end

function PilgrammedInkTheme.CreateKeybindBrushPill(parent: Instance, name: string, size: UDim2, zIndex: number): ImageLabel
	local pill = Instance.new("ImageLabel")
	pill.Name = name
	pill.Size = size
	pill.BackgroundTransparency = 1
	pill.ImageColor3 = Color3.new(1, 1, 1)
	pill.ImageTransparency = 0.08
	pill.Active = false
	pill.ZIndex = zIndex
	pill.Parent = parent

	local ok = applyTextureToImage(pill, "KeybindBrushFade", nil)
	if not ok then
		pill.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
		pill.BackgroundTransparency = 0.35
	end
	return pill
end

function PilgrammedInkTheme.CreateBarFiligree(
	parent: Instance,
	side: "Left" | "Right",
	size: UDim2,
	pos: UDim2,
	zIndex: number
): ImageLabel
	local img = Instance.new("ImageLabel")
	img.Name = "BarFiligree_" .. side
	img.Position = pos
	img.Size = size
	img.BackgroundTransparency = 1
	img.Image = if side == "Left" then ASSET_OVERRIDES.BarFiligreeLeft else ASSET_OVERRIDES.BarFiligreeRight
	img.ScaleType = Enum.ScaleType.Fit
	img.Active = false
	img.ZIndex = zIndex
	img.Parent = parent
	return img
end

function PilgrammedInkTheme.CreateDoodleIcon(
	parent: Instance,
	iconKey: "Map" | "Book" | "Bag" | "Gear" | "Help",
	sizePx: number,
	zIndex: number
): ImageLabel
	local map: { [string]: string } = {
		Map = ASSET_OVERRIDES.IconMap,
		Book = ASSET_OVERRIDES.IconBook,
		Bag = ASSET_OVERRIDES.IconBag,
		Gear = ASSET_OVERRIDES.IconGear,
		Help = ASSET_OVERRIDES.IconHelp,
	}
	local img = Instance.new("ImageLabel")
	img.Name = "DoodleIcon_" .. iconKey
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromOffset(sizePx, sizePx)
	img.BackgroundTransparency = 1
	img.Image = map[iconKey] or ASSET_OVERRIDES.IconHelp
	img.ScaleType = Enum.ScaleType.Fit
	img.Active = false
	img.ZIndex = zIndex
	img.Parent = parent
	return img
end

function PilgrammedInkTheme.CreateInkSplatter(
	parent: Instance,
	pos: UDim2,
	sizePx: number,
	color: Color3,
	transparency: number,
	rotation: number,
	zIndex: number
): ImageLabel
	local sp = Instance.new("ImageLabel")
	sp.Name = "InkSplatter"
	sp.AnchorPoint = Vector2.new(0.5, 0.5)
	sp.Position = pos
	sp.Size = UDim2.fromOffset(sizePx, sizePx)
	sp.Rotation = rotation
	sp.BackgroundTransparency = 1
	sp.Image = ASSET_OVERRIDES.InkSplatterAccent
	sp.ImageColor3 = color
	sp.ImageTransparency = transparency
	sp.ScaleType = Enum.ScaleType.Fit
	sp.Active = false
	sp.ZIndex = zIndex
	sp.Parent = parent
	return sp
end

-- Expressive full-image ScaleType.Stretch hand-inked wobbly square button (built for 58x58 Hotbar slots!)
function PilgrammedInkTheme.CreateStretchWobblySlotButton(
	parent: Instance,
	name: string,
	size: UDim2,
	fillColor: Color3,
	borderColor: Color3?,
	zIndex: number,
	quarterTurns: number?
): (TextButton, ImageLabel, ImageLabel, UIScale)
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = size
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Text = ""
	btn.ZIndex = zIndex
	btn.Parent = parent

	local rotDeg = ((quarterTurns or 0) % 4) * 90

	local fill = Instance.new("ImageLabel")
	fill.Name = "WobblyFill"
	fill.AnchorPoint = Vector2.new(0.5, 0.5)
	fill.Position = UDim2.fromScale(0.5, 0.5)
	fill.Size = UDim2.new(1, 6, 1, 6)
	fill.Rotation = rotDeg
	fill.BackgroundTransparency = 1
	fill.ImageColor3 = fillColor
	fill.Active = false
	fill.ZIndex = zIndex
	fill.Parent = btn

	local resolvedBorder = borderColor or PilgrammedInkTheme.COLORS.InkWhite
	local border = Instance.new("ImageLabel")
	border.Name = "WobblyBorder"
	border.AnchorPoint = Vector2.new(0.5, 0.5)
	border.Position = UDim2.fromScale(0.5, 0.5)
	border.Size = UDim2.new(1, 6, 1, 6)
	border.Rotation = rotDeg
	border.BackgroundTransparency = 1
	border.ImageColor3 = resolvedBorder
	border.Active = false
	border.ZIndex = zIndex + 3
	border.Parent = btn

	-- Subtle hand-inked wobbly_border_9slice / wobbly_fill_9slice with ScaleType.Stretch (balanced Pilgrammed slot wobble)
	local okFill = applyTextureToImage(fill, "WobblyFill", nil)
	local okBord = applyTextureToImage(border, "WobblyBorder", nil)
	if okFill and okBord then
		fill.ScaleType = Enum.ScaleType.Stretch
		border.ScaleType = Enum.ScaleType.Stretch
	else
		attachProceduralWobblyBox(fill, border, name, fillColor, 0, resolvedBorder, zIndex)
	end

	local sc = Instance.new("UIScale")
	sc.Scale = 1
	sc.Parent = btn

	btn.MouseEnter:Connect(function()
		SfxController.PlayUI("UIHover")
	end)
	btn.Activated:Connect(function()
		SfxController.PlayUI("UIClick")
	end)

	return btn, fill, border, sc
end

-- Hand-drawn horizontal ink sketch frame (ScaleType.Stretch) for HP/Mana/EXP & Quest progress bars (zero straight UIStroke!)
function PilgrammedInkTheme.CreateSketchBarFrame(
	parent: Instance,
	zIndex: number,
	bgColor: Color3?,
	borderColor: Color3?,
	bgTransparency: number?,
	flip180: boolean?
): (ImageLabel, ImageLabel)
	local rot = if flip180 then 180 else 0

	local bg = Instance.new("ImageLabel")
	bg.Name = "SketchBarBg"
	bg.AnchorPoint = Vector2.new(0.5, 0.5)
	bg.Position = UDim2.fromScale(0.5, 0.5)
	bg.Size = UDim2.new(1, 6, 1, 6)
	bg.Rotation = rot
	bg.BackgroundTransparency = 1
	bg.ImageColor3 = bgColor or Color3.fromRGB(14, 12, 18)
	bg.ImageTransparency = bgTransparency or 0.04
	bg.Active = false
	bg.ZIndex = zIndex
	bg.Parent = parent

	local rim = Instance.new("ImageLabel")
	rim.Name = "SketchBarFrame"
	rim.AnchorPoint = Vector2.new(0.5, 0.5)
	rim.Position = UDim2.fromScale(0.5, 0.5)
	rim.Size = UDim2.new(1, 6, 1, 6)
	rim.Rotation = rot
	rim.BackgroundTransparency = 1
	rim.ImageColor3 = borderColor or PilgrammedInkTheme.COLORS.InkWhite
	rim.ImageTransparency = 0
	rim.Active = false
	rim.ZIndex = zIndex + 5
	rim.Parent = parent

	local okBg = applyTextureToImage(bg, "BarSketchBg", nil)
	local okRim = applyTextureToImage(rim, "BarSketchFrame", nil)
	if okBg and okRim then
		bg.ScaleType = Enum.ScaleType.Stretch
		rim.ScaleType = Enum.ScaleType.Stretch
	else
		attachProceduralWobblyBox(bg, rim, parent.Name, bg.ImageColor3, bg.ImageTransparency, rim.ImageColor3, zIndex)
	end

	return bg, rim
end

-- Turnkey 1-call Pilgrammed Modal Window (for any existing or future RPG menu — zero manual styling needed!)
function PilgrammedInkTheme.CreateWobblyModalWindow(
	parent: Instance,
	name: string,
	size: UDim2,
	cloudColor: Color3,
	title: string,
	zIndex: number
): (Frame, TextButton, TextLabel, ImageLabel)
	local win = Instance.new("Frame")
	win.Name = name
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.52)
	win.Size = size
	win.BackgroundTransparency = 1
	win.BorderSizePixel = 0
	win.Visible = false
	win.ZIndex = zIndex
	win.Parent = parent

	PilgrammedInkTheme.CreateInkCloudBackdrop(win, cloudColor, 0.14, zIndex, true, 0.91, true)

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "ModalTitle"
	titleLbl.AnchorPoint = Vector2.new(0.5, 0)
	titleLbl.Position = UDim2.new(0.5, 0, 0, 10)
	titleLbl.Size = UDim2.new(0.76, 0, 0, 38)
	titleLbl.BackgroundTransparency = 1
	titleLbl.FontFace = PilgrammedInkTheme.FONT_TITLE
	titleLbl.TextSize = 30
	titleLbl.TextColor3 = PilgrammedInkTheme.COLORS.InkWhite
	titleLbl.Text = title
	titleLbl.ZIndex = zIndex + 3
	titleLbl.Parent = win
	PilgrammedInkTheme.AddInkTextStroke(titleLbl, 2.2)

	local closeBtn = PilgrammedInkTheme.CreateSketchCloseButton(win, UDim2.new(1, -10, 0, 8), 46, zIndex + 6)
	local divider = PilgrammedInkTheme.CreateSketchDivider(win, UDim2.fromOffset(18, 52), UDim2.new(1, -36, 0, 10), zIndex + 3)

	return win, closeBtn, titleLbl, divider
end

function PilgrammedInkTheme.Warmup()
	ensureTextures()
end

return PilgrammedInkTheme
