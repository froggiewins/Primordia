-- Primordia (Roblox) settings: sound, graphics, camera and interface options.
local SettingsMenu = {}

function SettingsMenu.init(App)
	local Ui = App.Ui
	local C = Ui.C

	local dim = Ui.make("TextButton", {
		Name = "SettingsDim",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 240, 1, 240),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		Visible = false,
		ZIndex = 40,
		Parent = App.gui,
	})
	local panel = Ui.panel({
		Name = "Settings",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(620, 640),
		ZIndex = 41,
		Parent = dim,
	})
	Ui.bubbles(dim, 14)
	Ui.autoScale(panel, 760, 740, 0.45, 1.1)
	Ui.pad(panel, 22)

	Ui.label("Settings", 40, {
		Font = Ui.Head,
		Size = UDim2.new(1, 0, 0, 46),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = panel,
	})
	local list = Ui.make("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 56),
		Size = UDim2.new(1, 0, 1, -128),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 6,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = panel,
	})
	Ui.list(list, 8)
	Ui.make("UIPadding", { PaddingRight = UDim.new(0, 10), Parent = list })

	local function section(text, order)
		Ui.label(text, 15, {
			Font = Ui.Bold,
			TextColor3 = C.accent,
			TextXAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, 0, 0, 24),
			LayoutOrder = order,
			Parent = list,
		})
	end

	local s = App.settings
	local function changed()
		App.applySettings()
	end
	local pct = function(v)
		return math.floor(v * 100 + 0.5) .. "%"
	end

	local controls = {}
	section("SOUND", 1)
	controls.music = Ui.slider(list, "Music", 0, 1, s.music, 0.05, pct, function(v)
		App.settings.music = v
		changed()
	end, 2)
	controls.sfx = Ui.slider(list, "Sound effects", 0, 1, s.sfx, 0.05, pct, function(v)
		App.settings.sfx = v
		changed()
	end, 3)
	section("GRAPHICS", 10)
	controls.graphics = Ui.options(list, "Quality", { "Low", "Medium", "High" }, s.graphics, function(v)
		App.settings.graphics = v
		changed()
	end, 11)
	controls.fov = Ui.slider(list, "Field of view", 50, 100, s.fov, 1, function(v)
		return tostring(v)
	end, function(v)
		App.settings.fov = v
		changed()
	end, 12)
	section("GAMEPLAY", 20)
	controls.damageNumbers = Ui.toggle(list, "Damage numbers", s.damageNumbers, function(v)
		App.settings.damageNumbers = v
		changed()
	end, 21)
	controls.cameraShake = Ui.toggle(list, "Camera shake when hurt", s.cameraShake, function(v)
		App.settings.cameraShake = v
		changed()
	end, 22)
	controls.showFps = Ui.toggle(list, "Show FPS", s.showFps, function(v)
		App.settings.showFps = v
		changed()
	end, 23)
	local note = Ui.label("", 14, {
		TextColor3 = C.dim,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = 30,
		Parent = list,
	})

	local bottom = Ui.make("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 54),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	Ui.list(bottom, 12, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
	local menuBtn = Ui.button("Main Menu", { Size = UDim2.new(0.38, 0, 1, 0), LayoutOrder = 1, Parent = bottom }, function()
		SettingsMenu.close()
		App.toTitle()
	end, "danger")
	Ui.button("Done", { Size = UDim2.new(0.38, 0, 1, 0), LayoutOrder = 2, Parent = bottom }, function()
		SettingsMenu.close()
	end, "primary")

	function SettingsMenu.open(inGame)
		local st = App.settings
		controls.music.set(st.music)
		controls.sfx.set(st.sfx)
		controls.graphics.set(st.graphics)
		controls.fov.set(st.fov)
		controls.damageNumbers.set(st.damageNumbers)
		controls.cameraShake.set(st.cameraShake)
		controls.showFps.set(st.showFps)
		menuBtn.Visible = inGame
		if #App.Config.MusicIds == 0 then
			note.Text = "No music tracks are set up yet. Add your own music ids to Config.MusicIds."
		else
			note.Text = ""
		end
		dim.Visible = true
		Ui.enter(panel, 0, 70)
		App.Fx.setBlur(true)
	end

	function SettingsMenu.close()
		if not dim.Visible then
			return
		end
		dim.Visible = false
		App.Fx.setBlur(false)
		App.remotes.SaveSettings:FireServer(App.settings)
	end

	function SettingsMenu.isOpen()
		return dim.Visible
	end

	return SettingsMenu
end

return SettingsMenu
