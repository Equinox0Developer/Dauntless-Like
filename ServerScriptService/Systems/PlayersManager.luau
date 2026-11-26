--// Module
local PlayersManager = {}
PlayersManager.__index = PlayersManager

--// Services
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

--// Folders
local assets = ReplicatedStorage:WaitForChild("Assets")

--// Assets
local weaponsAssets = assets:WaitForChild("Weapons")

--// Variables
local charactersFolder = workspace:WaitForChild("Players")

--// Tables
local playersTables = {}

--// Constants
local UPDATE_RATE = 1 / 2

local HEALTH_REGENERATION_FACTOR = UPDATE_RATE / 250
local STAMINA_REGENERATION_FACTOR = UPDATE_RATE / 50

--// Types
export type playerTable = typeof(setmetatable(
	{} :: {
		Player: Player,
		Name: string,
		Character: Model?,
		Active: boolean,
		ActivationGeneration: number,
		TotalHealth: number,
		ActualHealth: number,
		TotalStamina: number,
		ActualStamina: number,
	},
	PlayersManager
))

--// Functions
function PlayersManager:takeDamage(damage: number)
	local character = self.Character

	if not character then
		return
	end

	local newHealth = math.clamp(self.ActualHealth - damage, 0, self.TotalHealth)
	self.ActualHealth = newHealth
	self.Player:SetAttribute("ActualHealth", self.ActualHealth)

	if newHealth <= 0 then
		self.Active = false
		self.ActivationGeneration += 1
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.Health = 0
		end
	end
end

function PlayersManager:regenerateHealth()
	local actualHealth = self.ActualHealth
	local totalHealth = self.TotalHealth

	if actualHealth < totalHealth then
		local newHealth = math.clamp(actualHealth + (totalHealth * HEALTH_REGENERATION_FACTOR), 0, totalHealth)
		self.ActualHealth = newHealth
		self.Player:SetAttribute("ActualHealth", newHealth)
	end
end

function PlayersManager:regenerateStamina()
	local actualStamina = self.ActualStamina
	local totalStamina = self.TotalStamina

	if actualStamina < totalStamina then
		local newStamina = math.clamp(actualStamina + (totalStamina * STAMINA_REGENERATION_FACTOR), 0, totalStamina)
		self.ActualStamina = newStamina
		self.Player:SetAttribute("ActualStamina", newStamina)
	end
end

function PlayersManager:update()
	self:regenerateHealth()
	self:regenerateStamina()
end

function PlayersManager:activate()
	self.Active = true
	self.ActivationGeneration += 1
	local generation = self.ActivationGeneration

	task.defer(function()
		while self.Active and self.ActivationGeneration == generation do
			task.wait(UPDATE_RATE)
			if not self.Active or self.ActivationGeneration ~= generation then
				break
			end
			self:update()
		end
	end)
end

function PlayersManager:updateAttributes()
	local player = self.Player
	player:SetAttribute("TotalHealth", self.TotalHealth)
	player:SetAttribute("ActualHealth", self.ActualHealth)
	player:SetAttribute("TotalStamina", self.TotalStamina)
	player:SetAttribute("ActualStamina", self.ActualStamina)
end

function PlayersManager.setupModels(player: Player, character: Model)
	character.Parent = charactersFolder

	for _, child in character:GetChildren() do
		if child:IsA("BasePart") then
			CollectionService:AddTag(child, "Player")
		end
	end

	local weaponName = player:GetAttribute("Weapon")
	while not weaponName and player.Parent and player.Character == character and character.Parent do
		task.wait(0.05)
		weaponName = player:GetAttribute("Weapon")
	end

	if not weaponName or not player.Parent or player.Character ~= character or not character.Parent then
		return
	end

	local weaponTemplate = weaponsAssets:FindFirstChild(weaponName)
	if not weaponTemplate then
		warn(`Weapon asset '{weaponName}' was not found for {player.Name}`)
		return
	end

	local rightHand = character:FindFirstChild("RightHand") or character:WaitForChild("RightHand", 5)
	if not rightHand or not rightHand:IsA("BasePart") or player.Character ~= character or not character.Parent then
		return
	end

	local weaponModel = weaponTemplate:Clone()
	local handle = weaponModel:FindFirstChild("Handle")

	local main = handle and handle:FindFirstChild("Main")
	if not main or not (main:IsA("JointInstance") or main:IsA("WeldConstraint")) then
		weaponModel:Destroy()
		warn(`Weapon asset '{weaponName}' has no valid Handle.Main joint`)
		return
	end

	main.Part0 = rightHand
	weaponModel:PivotTo(rightHand.CFrame)
	weaponModel.Parent = character
end

function PlayersManager.characterAdded(playerTable: playerTable, model: Model)
	playerTable.ActualHealth = playerTable.TotalHealth
	playerTable.ActualStamina = playerTable.TotalStamina
	playerTable.Character = model

	playerTable:updateAttributes()
	PlayersManager.setupModels(playerTable.Player, model)

	if playerTable.Character ~= model or playerTable.Player.Character ~= model then
		return
	end

	playerTable:activate()
end

function PlayersManager.characterRemoving(playerTable: playerTable, model: Model)
	if playerTable.Character ~= model then
		return
	end

	playerTable.Active = false
	playerTable.ActivationGeneration += 1
	playerTable.Character = nil
end

function PlayersManager.getPlayerTable(player: Player)
	return playersTables[player]
end

function PlayersManager.createPlayer(player: Player)
	local playerTable = {
		Player = player,
		Name = player.Name,
		Character = nil,
		Active = false,
		ActivationGeneration = 0,
		TotalHealth = 100,
		ActualHealth = 80,
		TotalStamina = 100,
		ActualStamina = 80,
	}

	setmetatable(playerTable, PlayersManager)

	playerTable:updateAttributes()

	playersTables[player] = playerTable

	if player.Character then
		PlayersManager.characterAdded(playerTable, player.Character)
	end

	player.CharacterAdded:Connect(function(model: Model)
		PlayersManager.characterAdded(playerTable, model)
	end)

	player.CharacterRemoving:Connect(function(model: Model)
		PlayersManager.characterRemoving(playerTable, model)
	end)

	player:SetAttribute("Table", true)

	return playerTable
end

function PlayersManager.playerAdded(player: Player)
	PlayersManager.createPlayer(player)
end

function PlayersManager.playerRemoving(player: Player)
	playersTables[player] = nil
end

--// Return
return PlayersManager
