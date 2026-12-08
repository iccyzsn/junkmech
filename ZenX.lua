        activityLines[3].Text = string.format("Repairs: %s   Wheels: %s   Paints: %s", tostring(s.Repaired or 0), tostring(s.Wheels or 0), tostring(s.Painted or 0))
        activityLines[4].Text = "Best recorded profit: " .. money(s.BestProfit)
        activityLines[5].Text = "Profile status: Connected"
        contextStatus.Text = "Context adapter: Connected"
        renderVehicles(snapshot)
    else
        cashStat.Value.Text = "Not connected"
        netStat.Value.Text = "Not connected"
        garageStat.Value.Text = "Not connected"
        activityLines[5].Text = "Profile status: Waiting for context"
        contextStatus.Text = "Context adapter: Not connected"
        renderVehicles(nil)
    end
    healthLines[1].Text = "Remote inventory: " .. tostring(#State.remotes) .. " objects"
    healthLines[2].Text = "Prompt inventory: " .. tostring(#State.prompts) .. " objects"
    healthLines[3].Text = "Player attributes: available"
    healthLines[4].Text = "Security conclusion: server validation unknown"
end

State.RunAllScans = function()
    if State.scanBusy then return end
    State.scanBusy = true
    scanRemotes()
    scanPrompts()
    renderRemotes()
    renderPrompts()
    scanSecurity()
    scanMarket()
    refreshDashboard()
    State.scanBusy = false
end

refreshButton.MouseButton1Click:Connect(function()
    refreshDashboard()
    if State.page == "Recon" then
        scanRemotes()
        scanPrompts()
        renderRemotes()
        renderPrompts()
    elseif State.page == "Security" then
        scanSecurity()
    elseif State.page == "Market" then
        scanMarket()
    end
    log("Dashboard refreshed.", Theme.green)
end)

local collapsed = false
minimize.MouseButton1Click:Connect(function()
    collapsed = not collapsed
    body.Visible = not collapsed
    root.Size = collapsed and UDim2.fromOffset(1040, 65) or UDim2.fromOffset(1040, 690)
    minimize.Text = collapsed and "+" or "—"
end)
close.MouseButton1Click:Connect(function()
    gui:Destroy()
    _G.__ZENX_GUI = nil
end)

-- Drag window from titlebar
local dragging, dragStart, startPosition
topbar.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPosition = root.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        root.Position = UDim2.new(startPosition.X.Scale, startPosition.X.Offset + delta.X, startPosition.Y.Scale, startPosition.Y.Offset + delta.Y)
    end
end)

selectPage("Overview")
refreshDashboard()
task.delay(1, function()
    if not gui.Parent then return end
    State.RunAllScans()
end)

-- Keep profile cards current without rescanning the whole world every frame.
task.spawn(function()
    while gui.Parent do
        task.wait(2)
        if not gui.Parent then break end
        refreshDashboard()
    end
end)

log("Use Recon to inspect object names and paths; no remote calls are made.", Theme.muted)
