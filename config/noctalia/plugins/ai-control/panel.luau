--!nonstrict
-- Attached frosted-glass Material 3 popover panel for local/ai-control.
-- Uses Material 3 semantic color roles exclusively so wallpaper, light/dark,
-- and OLED pure-black themes apply live.

local STATE_KEY = "ai_control"
local PANEL_ID = "local/ai-control:panel"

local snap = noctalia.state.get(STATE_KEY) or {
	summary_state = "idle",
	active_count = 0,
	services = {},
	basalt = {},
	gpu = { state = "none" },
	antigravity = {},
	urls = { open_webui = "http://127.0.0.1:8080" },
	busy = false,
	refreshing_usage = false,
}

local nonceCounter = 0

local function sendCommand(action)
	nonceCounter = nonceCounter + 1
	noctalia.state.set("command", {
		nonce = noctalia.nowMs() * 1000 + nonceCounter,
		action = action,
	})
end

local function truncate(str, maxLen)
	local s = tostring(str or "")
	if #s <= maxLen then
		return s
	end
	return s:sub(1, maxLen - 1) .. "…"
end

local function formatTokens(n)
	local num = tonumber(n)
	if not num then
		return nil
	end
	if num >= 1000000 then
		return string.format("%.1fM ctx", num / 1000000)
	elseif num >= 1000 then
		return string.format("%dK ctx", math.floor(num / 1000 + 0.5))
	end
	return string.format("%d ctx", num)
end

local function formatGpuLine(gpu)
	if type(gpu) ~= "table" or gpu.state == "none" then
		return "No NVIDIA dGPU detected", "on_surface_variant"
	end
	if gpu.state == "d3cold" then
		return "NVIDIA dGPU: D3cold (Suspended)", "on_surface_variant"
	end
	local name = (type(gpu.name) == "string" and gpu.name ~= "") and gpu.name or "NVIDIA GPU"
	name = name:gsub(" Laptop GPU$", "")
	local used = tonumber(gpu.vram_used_mib)
	local tot = tonumber(gpu.vram_total_mib)
	local temp = tonumber(gpu.temp_c)
	local pwr = tonumber(gpu.power_w)
	local parts = { name }
	if used and tot then
		parts[#parts + 1] = string.format("%.1f/%.1fG", used / 1024, tot / 1024)
	end
	if temp then
		parts[#parts + 1] = string.format("%d°C", temp)
	end
	if pwr then
		parts[#parts + 1] = string.format("%dW", pwr)
	end
	return table.concat(parts, " · "), "primary"
end

local function formatQuotaRow(pct5h, rst5h, pctWk, rstWk)
	local p5 = tonumber(pct5h)
	local pw = tonumber(pctWk)
	if not p5 and not pw then
		return "Loading…"
	end
	local s5 = p5 and (tostring(p5) .. "%") or "—"
	if type(rst5h) == "string" and rst5h ~= "" then
		s5 = s5 .. " (" .. rst5h .. ")"
	end
	local sw = pw and (tostring(pw) .. "%") or "—"
	if type(rstWk) == "string" and rstWk ~= "" then
		sw = sw .. " (" .. rstWk .. ")"
	end
	return "5h " .. s5 .. " · wk " .. sw
end

local function infoRow(label, value, valueColor)
	return ui.row({ align = "center", gap = 8 }, {
		ui.label({ text = label, color = "on_surface_variant", width = 62, fontSize = 11 }),
		ui.label({
			text = tostring(value),
			color = valueColor or "on_surface",
			fontSize = 11,
			fontWeight = valueColor ~= nil and "bold" or nil,
		}),
	})
end

local function serviceRow(title, state, isBusy, toggleHandler, restartHandler)
	local isOn = state == "active"
	local isFailed = state == "failed"
	local isStopping = isOn or state == "activating" or state == "reloading"
	local isTransition = state == "activating" or state == "deactivating" or state == "reloading"
	local stateLabel = isOn and "Active" or (isFailed and "Failed" or (isTransition and state or "Off"))
	local stateColor = isOn and "primary" or (isFailed and "error" or (isTransition and "tertiary" or "on_surface_variant"))

	local controls = {}
	if restartHandler then
		controls[#controls + 1] = ui.button({
			glyph = "refresh",
			variant = "ghost",
			tooltip = "Restart " .. title,
			enabled = isOn and not isBusy,
			onClick = restartHandler,
		})
	end
	controls[#controls + 1] = ui.button({
		text = isStopping and "Stop" or "Start",
		variant = isStopping and "ghost" or "primary",
		enabled = not isBusy,
		onClick = toggleHandler,
	})

	return ui.row({ align = "center", gap = 8 }, {
		ui.column({ gap = 0, flexGrow = 1 }, {
			ui.label({ text = title, color = "on_surface", fontSize = 12, fontWeight = isOn and "bold" or nil }),
			ui.label({ text = stateLabel, color = stateColor, fontSize = 10 }),
		}),
		ui.row({ align = "center", gap = 4 }, controls),
	})
end

local function render()
	local isBusy = snap.busy == true
	local isRefreshingUsage = snap.refreshing_usage == true
	local st = snap.summary_state or "idle"
	local svc = type(snap.services) == "table" and snap.services or {}
	local agy = type(snap.antigravity) == "table" and snap.antigravity or {}
	local urls = type(snap.urls) == "table" and snap.urls or {}
	local activeCount = tonumber(snap.active_count) or 0

	local gpuText, gpuColor = formatGpuLine(snap.gpu)

	local headerGlyphColor = "on_surface_variant"
	if st == "gpu" then
		headerGlyphColor = "primary"
	elseif st == "remote" or st == "web" then
		headerGlyphColor = "tertiary"
	end

	local rows = {
		ui.row({ align = "center", gap = 10 }, {
			ui.glyph({ name = "sparkles", size = 20, color = headerGlyphColor }),
			ui.column({ gap = 0, flexGrow = 1 }, {
				ui.label({ text = "AI Mission Control", color = "on_surface", fontSize = 14, fontWeight = "bold" }),
				ui.label({ text = gpuText, color = gpuColor, fontSize = 11 }),
			}),
			ui.button({
				glyph = "refresh",
				variant = "ghost",
				tooltip = "Refresh Antigravity Quota",
				enabled = not isRefreshingUsage,
				onClick = "onRefreshUsageClicked",
			}),
			ui.button({ glyph = "close", variant = "ghost", tooltip = "Close", onClick = "onCloseClicked" }),
		}),
	}

	-- Antigravity quota & active context
	local geminiLine = formatQuotaRow(agy.gemini_5h_pct, agy.gemini_5h_reset, agy.gemini_wk_pct, agy.gemini_wk_reset)
	local thirdPartyLine = formatQuotaRow(agy.third_party_5h_pct, agy.third_party_5h_reset, agy.third_party_wk_pct, agy.third_party_wk_reset)

	local activeConvText = "Idle"
	local activeConvColor = nil
	if (tonumber(agy.active_count) or 0) > 0 then
		local title = truncate(agy.active_title or "Session", 24)
		local ctxStr = formatTokens(agy.active_context_tokens)
		if ctxStr then
			activeConvText = title .. " · " .. ctxStr
		else
			activeConvText = title
		end
		activeConvColor = "primary"
	end

	local agyRows = {
		ui.label({ text = "ANTIGRAVITY", color = "on_surface_variant", fontSize = 10, fontWeight = "bold" }),
		infoRow("Gemini", geminiLine, (tonumber(agy.gemini_5h_pct) or 100) <= 20 and "tertiary" or nil),
		infoRow("3P", thirdPartyLine, nil),
		infoRow("Active", activeConvText, activeConvColor),
	}
	if type(agy.active_model) == "string" and agy.active_model ~= "" then
		agyRows[#agyRows + 1] = infoRow("Model", truncate(agy.active_model, 30), nil)
	end
	rows[#rows + 1] = ui.column({ gap = 4 }, agyRows)

	-- Presets row
	local hasStoppable = activeCount > 0
	if not hasStoppable then
		for _, key in ipairs({ "basalt", "open_webui", "ollama", "t3code", "agy_acp", "agy_remote" }) do
			local s = svc[key]
			if s == "active" or s == "activating" or s == "reloading" then
				hasStoppable = true
				break
			end
		end
	end
	rows[#rows + 1] = ui.row({ gap = 6 }, {
		ui.button({
			text = "Chat",
			glyph = "player-play",
			variant = "primary",
			enabled = not isBusy,
			onClick = "onPresetChat",
		}),
		ui.button({
			text = "Remote",
			glyph = "device-mobile",
			variant = "ghost",
			enabled = not isBusy,
			onClick = "onPresetRemote",
		}),
		ui.button({
			text = "Stop All",
			glyph = "player-stop",
			variant = "ghost",
			enabled = hasStoppable and not isBusy,
			onClick = "onPresetStopAll",
		}),
	})

	-- Service controls
	local basaltLabel = "Basalt (Qwen4)"
	if svc.basalt == "active" and type(snap.basalt) == "table" and snap.basalt.ready == true then
		basaltLabel = "Basalt (Qwen4 · Ready)"
	end

	rows[#rows + 1] = ui.column({ gap = 6 }, {
		ui.label({ text = "SERVICES", color = "on_surface_variant", fontSize = 10, fontWeight = "bold" }),
		serviceRow(basaltLabel, svc.basalt or "inactive", isBusy, "onToggleBasalt", "onRestartBasalt"),
		serviceRow("Open WebUI (:8080)", svc.open_webui or "inactive", isBusy, "onToggleOpenWebui", nil),
		serviceRow("Ollama", svc.ollama or "inactive", isBusy, "onToggleOllama", nil),
		serviceRow("T3 Code (:3773)", svc.t3code or "inactive", isBusy, "onToggleT3code", nil),
		serviceRow("AGY ACP (:8765)", svc.agy_acp or "inactive", isBusy, "onToggleAgyAcp", nil),
		serviceRow("AGY Remote", svc.agy_remote or "inactive", isBusy, "onToggleAgyRemote", nil),
	})

	-- Footer quick actions
	local hasT3Url = type(urls.t3code) == "string" and urls.t3code ~= ""
	local hasAcpUrl = type(urls.agy_acp) == "string" and urls.agy_acp ~= ""

	rows[#rows + 1] = ui.row({ gap = 6 }, {
		ui.button({
			text = "WebUI",
			glyph = "external-link",
			variant = "ghost",
			enabled = svc.open_webui == "active",
			onClick = "onOpenWebuiClicked",
		}),
		ui.button({
			text = "Copy T3",
			glyph = "copy",
			variant = "ghost",
			enabled = hasT3Url and svc.t3code == "active",
			onClick = "onCopyT3Clicked",
		}),
		ui.button({
			text = "Copy ACP",
			glyph = "copy",
			variant = "ghost",
			enabled = hasAcpUrl and svc.agy_acp == "active",
			onClick = "onCopyAcpClicked",
		}),
	})

	panel.render(ui.column({ padding = 16, gap = 10, flexGrow = 1 }, rows))
end

noctalia.state.watch(STATE_KEY, function(value)
	if type(value) == "table" then
		snap = value
		render()
	end
end)

function onCloseClicked()
	noctalia.togglePanel(PANEL_ID)
end

function onRefreshUsageClicked()
	sendCommand("refresh_usage")
end

function onPresetChat()
	sendCommand("preset:chat")
end

function onPresetRemote()
	sendCommand("preset:remote")
end

function onPresetStopAll()
	sendCommand("preset:stop-all")
end

function onToggleBasalt()
	sendCommand("toggle:basalt")
end

function onRestartBasalt()
	sendCommand("restart:basalt")
end

function onToggleOpenWebui()
	sendCommand("toggle:open_webui")
end

function onToggleOllama()
	sendCommand("toggle:ollama")
end

function onToggleT3code()
	sendCommand("toggle:t3code")
end

function onToggleAgyAcp()
	sendCommand("toggle:agy_acp")
end

function onToggleAgyRemote()
	sendCommand("toggle:agy_remote")
end

function onOpenWebuiClicked()
	sendCommand("open_webui")
end

function onCopyT3Clicked()
	local urls = type(snap.urls) == "table" and snap.urls or {}
	if type(urls.t3code) == "string" and urls.t3code ~= "" then
		noctalia.copyToClipboard(urls.t3code, "text/plain")
	end
end

function onCopyAcpClicked()
	local urls = type(snap.urls) == "table" and snap.urls or {}
	if type(urls.agy_acp) == "string" and urls.agy_acp ~= "" then
		noctalia.copyToClipboard(urls.agy_acp, "text/plain")
	end
end

render()
