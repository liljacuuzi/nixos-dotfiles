--!nonstrict
-- Bar widget for local/uxplay:
--   Idle (off):        dimmed tablet icon, no capsule fill, no text
--   Waiting (on):      accent capsule fill ("primary_container") + "iPad"
--   Mirroring (active): highlighted capsule fill ("primary") + "iPad"
-- Uses Material 3 semantic color roles exclusively so Noctalia's desktop-wide
-- wallpaper/light/dark/OLED theming updates the widget live.

local STATE_KEY = "uxplay"
local PANEL_ID = "local/uxplay:panel"

local snap = noctalia.state.get(STATE_KEY) or {
	state = "off",
	local_ip = "Offline",
	airplay_name = "nixos-laptop",
	target_width = 1920,
	target_height = 1080,
	target_fps = 60,
	audio_enabled = true,
}

local canFillCapsule = barWidget.setCapsuleFill ~= nil and barWidget.hasCapsule ~= nil
local capsuleSeen = nil
local nonceCounter = 0

local function sendCommand(action)
	nonceCounter = nonceCounter + 1
	noctalia.state.set("command", {
		nonce = noctalia.nowMs() * 1000 + nonceCounter,
		action = action,
	})
end

local function tooltipRows()
	local rows = {}
	local st = snap.state or "off"

	if st == "mirroring" then
		local statusVal = (type(snap.client) == "string" and snap.client ~= "")
			and ("Mirroring (" .. snap.client .. ")")
			or "Mirroring"
		rows[#rows + 1] = { key = "Status", value = statusVal }
	elseif st == "waiting" then
		rows[#rows + 1] = { key = "Status", value = "Waiting for connection" }
	else
		rows[#rows + 1] = { key = "Status", value = "Off" }
	end

	rows[#rows + 1] = { key = "Local IP", value = tostring(snap.local_ip or "Offline") }

	local tw = tonumber(snap.target_width) or 1920
	local th = tonumber(snap.target_height) or 1080
	local tf = tonumber(snap.target_fps) or 60

	if st == "mirroring" then
		local w = tonumber(snap.width) or tw
		local h = tonumber(snap.height) or th
		local f = tonumber(snap.fps) or tf
		rows[#rows + 1] = { key = "Stream", value = string.format("%dx%d @ %d fps", w, h, f) }
	elseif st == "waiting" then
		rows[#rows + 1] = { key = "Stream", value = string.format("Target %dx%d @ %d fps", tw, th, tf) }
	end

	rows[#rows + 1] = { key = "AirPlay", value = tostring(snap.airplay_name or "nixos-laptop") }

	if type(snap.pin) == "string" and snap.pin ~= "" then
		rows[#rows + 1] = { key = "PIN", value = snap.pin }
	end

	return rows
end

local function render()
	local st = snap.state or "off"
	local hasCap = canFillCapsule and barWidget.hasCapsule()
	capsuleSeen = hasCap

	local fillRole = nil
	local fgRole = "on_surface_variant"
	local showLabel = false
	local boldLabel = false

	if st == "mirroring" then
		showLabel = true
		boldLabel = true
		if hasCap then
			fillRole = "primary"
			fgRole = "on_primary"
		else
			fgRole = "primary"
		end
	elseif st == "waiting" then
		showLabel = true
		if hasCap then
			fillRole = "primary_container"
			fgRole = "on_primary_container"
		else
			fgRole = "tertiary"
		end
	end

	if canFillCapsule then
		barWidget.setCapsuleFill(fillRole)
	end

	-- Separate keys per state so retained nodes never keep stale color/weight props.
	local parts = {
		ui.glyph({
			key = st .. "-glyph",
			name = "device-tablet",
			color = fgRole,
		}),
	}
	if showLabel then
		parts[#parts + 1] = ui.label({
			key = st .. "-label",
			text = "iPad",
			color = fgRole,
			fontWeight = boldLabel and "bold" or nil,
		})
	end

	local container = barWidget.isVertical() and ui.column or ui.row
	barWidget.render(container({ key = st, gap = 5, align = "center" }, parts))
	barWidget.setTooltip(tooltipRows())
end

if canFillCapsule then
	noctalia.setUpdateInterval(2000)
	function update()
		if barWidget.hasCapsule() ~= capsuleSeen then
			render()
		end
	end
end

noctalia.state.watch(STATE_KEY, function(value)
	if type(value) == "table" then
		snap = value
		render()
	end
end)

function onClick()
	sendCommand("toggle")
end

function onRightClick()
	noctalia.togglePanel(PANEL_ID)
end

render()
