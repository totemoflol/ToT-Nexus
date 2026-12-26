--[[
    UI/Controls/Keybind.lua
    A key setting: press the box, then the key. Escape leaves it as it is, Backspace clears it
    (Clearable = true). The setting holds the key's name ("RightShift", "F6") or "None".
    Takes the place of the Bee Swarm script's file of the same name: no key is shown as "?", waiting for one as "...".

        section:AddKeybind({ Text = "Stop Everything Key", Flag = "ui.stopkey", Clearable = true })
]]

local require = ... -- module loader passed in by Main.lua (see Main.lua)

local Binding = require("UI/Binding")
local Create = require("UI/Create")
local Field = require("UI/Controls/Field")
local Services = require("Core/Services")
local Theme = require("UI/Theme")

local WAIT_SECONDS = 6 -- without a key press the box gives up

return function(section, options)
    local control = { Section = section }
    local window = section.Window
    local frame = Create("Frame", {
        Name = "Keybind",
        BackgroundTransparency = 1,
        LayoutOrder = Create.nextOrder(),
        Parent = section.Box,
    })
    control.Frame = frame

    local value, field
    local listening = nil -- { Connection, Timer } while waiting for a key

    local function show()
        field:SetValue(listening and "..." or value == "None" and "?" or value)
    end
    local function apply(newValue)
        value = type(newValue) == "string" and newValue ~= "" and newValue or "None"
        if field then
            show()
        end
    end
    local function stop()
        if listening then
            listening.Connection:Disconnect()
            task.cancel(listening.Timer)
            listening = nil
            show()
            -- the window's own key handler may still be about to see this press
            task.defer(function()
                window.Capturing = false
            end)
        end
    end
    local function listen()
        if listening then
            stop()
            return
        elseif window.Capturing then
            return
        elseif not Services.UserInputService.KeyboardEnabled then
            window:Notify(options.Text, "This needs a keyboard", 3)
            return
        end
        window.Capturing = true
        listening = {
            Connection = Services.UserInputService.InputBegan:Connect(function(input)
                local key = input.KeyCode
                if input.UserInputType ~= Enum.UserInputType.Keyboard or key == Enum.KeyCode.Unknown then
                    return
                end
                local cleared = key == Enum.KeyCode.Backspace and options.Clearable
                if key ~= Enum.KeyCode.Escape and (cleared or key ~= Enum.KeyCode.Backspace) then
                    value = cleared and "None" or key.Name
                    Binding.write(control, options, value)
                end
                stop()
            end),
            Timer = task.delay(WAIT_SECONDS, function()
                -- `stop` cancels this very thread, so hand over to a new one
                task.defer(stop)
            end),
        }
        show()
    end
    window.Maid:Give(stop)

    apply(Binding.attach(control, options, apply))
    Theme.layout(frame, function(_, sizes, modern)
        frame:ClearAllChildren()
        local width = Field.width(options, modern)
        frame.Size = UDim2.new(width.Scale, width.Offset, 0, sizes.ControlHeight)
        field = Field.build(section, frame, options, { Classic = "pair", Arrow = false })
        field.Button.MouseButton1Click:Connect(listen)
        show()
    end)
    section:_register(frame, options.Text, options.Tooltip)

    function control:Set(newValue)
        apply(newValue)
        Binding.write(control, options, value)
    end

    function control:Get()
        return value
    end

    return control
end
