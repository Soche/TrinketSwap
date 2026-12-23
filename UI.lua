-- Trinket Swap: settings window, minimap button and addon compartment entry.

local ADDON, ns = ...
local ICON = "Interface\\Icons\\INV_Jewelry_Talisman_07"
local SLOT_INFO = {
    [ns.TRINKET1] = { "Top trinket", "Interface\\Paperdoll\\UI-PaperDoll-Slot-Trinket" },
    [ns.TRINKET2] = { "Bottom trinket", "Interface\\Paperdoll\\UI-PaperDoll-Slot-Trinket" },
    [ns.HANDS] = { "Gloves", "Interface\\Paperdoll\\UI-PaperDoll-Slot-Hands" },
    [ns.FEET] = { "Boots", "Interface\\Paperdoll\\UI-PaperDoll-Slot-Feet" },
}
local ROWS = {
    { set = "mount", text = "While you're riding" },
    { set = "dawn", text = "Plaguelands, Scholomance and Stratholme" },
}

local GetIconByID = (C_Item and C_Item.GetItemIconByID) or GetItemIcon

local window, slotButtons = nil, {}

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------

local function DropOnSlot(button)
    local kind, _, link = GetCursorInfo()
    if kind ~= "item" then return end
    ClearCursor()
    ns.SetSlot(button.set, button.slot, link)
end

local function CreateSlotButton(parent, set, slot)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(36, 36)
    b.set, b.slot = set, slot
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetScript("OnReceiveDrag", DropOnSlot)
    b:SetScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then
            ns.SetSlot(self.set, self.slot, nil)
        else
            DropOnSlot(self)
        end
    end)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if self.link then
            GameTooltip:SetHyperlink(self.link)
            if not ns.Available(self.link) then
                GameTooltip:AddLine("Not in your bags, so it's skipped.", 1, 0.3, 0.3)
            end
        else
            GameTooltip:SetText(SLOT_INFO[self.slot][1])
            GameTooltip:AddLine("Empty: your normal item stays on.", 0.6, 0.6, 0.6)
        end
        GameTooltip:AddLine("Drag an item here to set it.", 0, 1, 0)
        GameTooltip:AddLine("Right-click to clear.", 0, 1, 0)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    slotButtons[#slotButtons + 1] = b
    return b
end

local function CreateRow(parent, info)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(400, 50)

    local name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    name:SetPoint("TOPLEFT", 6, -6)
    name:SetText(ns.SET_NAME[info.set])

    local text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
    text:SetWidth(150)
    text:SetJustifyH("LEFT")
    text:SetText(info.text)

    for i, slot in ipairs(ns.SET_SLOTS[info.set]) do
        CreateSlotButton(row, info.set, slot):SetPoint("LEFT", 166 + (i - 1) * 42, 0)
    end

    local clear = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
    clear:SetSize(54, 22)
    clear:SetPoint("RIGHT", -4, 0)
    clear:SetText("Clear")
    clear:SetScript("OnClick", function() ns.ClearSet(info.set) end)
    return row
end

local function UpdateWindow()
    if not window or not window:IsShown() then return end
    local db = ns.DB()
    window.enabled:SetChecked(db.enabled)
    window.minimap:SetChecked(not db.minimap.hide)
    for _, b in ipairs(slotButtons) do
        b.link = db.sets[b.set] and db.sets[b.set][b.slot]
        local id = ns.ItemID(b.link)
        local have = not id or ns.Available(b.link)
        b.icon:SetTexture(id and GetIconByID(id) or SLOT_INFO[b.slot][2])
        b.icon:SetDesaturated(not have)
        b.icon:SetAlpha(have and 1 or 0.5)
    end
    window.status:SetText(ns.Status())
end
ns.OnChanged = UpdateWindow

local function CreateCheck(parent, label, onClick)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    local text = c:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    text:SetPoint("LEFT", c, "RIGHT", 2, 0)
    text:SetText(label)
    c:SetScript("OnClick", function(self) onClick(self:GetChecked()) end)
    return c
end

local function CreateWindow()
    local f = CreateFrame("Frame", "TrinketSwapFrame", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(430, 212)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:Hide()
    tinsert(UISpecialFrames, f:GetName())  -- close with Escape

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.title:SetPoint("TOP", 0, -5)
    f.title:SetText("Trinket Swap")

    f.enabled = CreateCheck(f, "Swap automatically", function(checked) ns.SetEnabled(checked) end)
    f.enabled:SetPoint("TOPLEFT", 12, -30)
    f.minimap = CreateCheck(f, "Minimap button", function(checked) ns.SetMinimapShown(checked) end)
    f.minimap:SetPoint("LEFT", f.enabled, "LEFT", 230, 0)

    for i, info in ipairs(ROWS) do
        CreateRow(f, info):SetPoint("TOPLEFT", 14, -62 - (i - 1) * 54)
    end

    f.status = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.status:SetPoint("BOTTOMLEFT", 16, 14)
    f.status:SetPoint("BOTTOMRIGHT", -16, 14)
    f.status:SetJustifyH("LEFT")

    f:SetScript("OnShow", UpdateWindow)
    return f
end

function ns.ToggleWindow()
    window = window or CreateWindow()
    window:SetShown(not window:IsShown())
end

---------------------------------------------------------------------------
-- Minimap button
---------------------------------------------------------------------------

local minimapButton

local function PositionMinimapButton()
    local angle = math.rad(ns.DB().minimap.angle)
    local x, y = math.cos(angle), math.sin(angle)
    local radius = Minimap:GetWidth() / 2 + 5
    if GetMinimapShape and GetMinimapShape() == "SQUARE" then
        local edge = math.max(math.abs(x), math.abs(y))
        x, y = x / edge, y / edge
    end
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", x * radius, y * radius)
end

local function DragMinimapButton()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    ns.DB().minimap.angle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
    PositionMinimapButton()
end

local function ShowTooltip(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    GameTooltip:SetText("Trinket Swap")
    GameTooltip:AddLine(ns.Status())
    GameTooltip:AddLine("Left-click: settings", 1, 1, 1)
    GameTooltip:AddLine("Right-click: turn on/off", 1, 1, 1)
    GameTooltip:AddLine("Drag: move this button", 1, 1, 1)
    GameTooltip:Show()
end

local function HandleClick(mouse)
    if mouse == "RightButton" then
        ns.SetEnabled(not ns.DB().enabled)
    else
        ns.ToggleWindow()
    end
end

local function CreateMinimapButton()
    local b = CreateFrame("Button", "TrinketSwapMinimapButton", Minimap)
    b:SetSize(31, 31)
    b:SetFrameStrata("MEDIUM")
    b:SetFrameLevel(8)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetTexture(ICON)
    icon:SetSize(20, 20)
    icon:SetPoint("TOPLEFT", 7, -5)

    local border = b:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    b:SetScript("OnClick", function(_, mouse) HandleClick(mouse) end)
    b:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", DragMinimapButton) end)
    b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    b:SetScript("OnEnter", ShowTooltip)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

function ns.SetMinimapShown(shown)
    ns.DB().minimap.hide = not shown
    minimapButton:SetShown(shown and true or false)
    UpdateWindow()
end

function ns.OnLogin()
    local db = ns.DB()
    db.minimap.angle = db.minimap.angle or 200
    minimapButton = CreateMinimapButton()
    PositionMinimapButton()
    minimapButton:SetShown(not db.minimap.hide)
end

---------------------------------------------------------------------------
-- Addon compartment (the addon list dropdown by the minimap)
---------------------------------------------------------------------------

function TrinketSwap_OnAddonCompartmentClick(_, mouse) HandleClick(mouse) end
function TrinketSwap_OnAddonCompartmentEnter(_, button) ShowTooltip(button) end
function TrinketSwap_OnAddonCompartmentLeave() GameTooltip:Hide() end
