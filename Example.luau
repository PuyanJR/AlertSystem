-- @david.ltc 12.30.2026
--put this in startergui or starterplayer i dont really fucking care just make it a localscript

local AlertSystem = require(game.ReplicatedStorage.AlertSystem)

AlertSystem.Show("Saved!", Color3.fromRGB(85, 255, 0), 3)
AlertSystem.Show("Warning!", { Color = Color3.new(1, 0.2, 0.2), Priority = true, Duration = 5 })

-- exact drop-in for the original Remote.Alert payload:
game.ReplicatedStorage.Remote.Alert.OnClientEvent:Connect(AlertSystem.Show)
