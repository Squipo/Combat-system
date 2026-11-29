--DISCORD:squipo_| ROBLOX:squipo_0

--SERVICESS
local playerserv = game:GetService("Players")
local rs = game:GetService("ReplicatedStorage")
local debris = game:GetService("Debris")

--Modules

local event = rs:WaitForChild("Events").Slash
local blockevent = rs:WaitForChild("Events").Block

--ASSETS
local animations = {
	parry = Instance.new("Animation"),
	stun = Instance.new("Animation")
	
}
animations.parry.AnimationId = "rbxassetid://136840500235295"
animations.stun.AnimationId = "rbxassetid://83738392468806"

local combodata = {}
local vfx_folder = rs:WaitForChild("VFX")
             
local vfxs = {
	block =  vfx_folder.Block,
	parry = vfx_folder.Parry,
	slash = vfx_folder.Slash
}
local sfx_folder = rs:WaitForChild("SFX")


local sfxs = {
	parry = sfx_folder:WaitForChild("Parry_Atk"),
	block = sfx_folder:WaitForChild("Block"),
	slash = sfx_folder:WaitForChild("Slash"),
	crit = sfx_folder:WaitForChild("Crit"),
}

--CONFIGS

local size = Vector3.new(4,4,4) 
local stuntime = 1
local parrystun = 2
local resettime = 2
local parrywindow = 0.5
local endcombocd = 1

--ATTRIBUTE CREATION
playerserv.PlayerAdded:Connect(function(player)
	if player == nil  then return end
	player:SetAttribute("combo",1)
	player:SetAttribute("lastcombotime",0)
	player:SetAttribute("damagemodifier",0)
	player:SetAttribute("knockbackbmodifier",0)
	player.CharacterAdded:Connect(function(char)
	if char == nil then return end
		char:SetAttribute("Blocking",false)
		char:SetAttribute("Parrying",false)
		char:SetAttribute("CanBlock",true)
		char:SetAttribute("Stunned",false)
		char:SetAttribute("Defense",1)
		char:SetAttribute("Strength",1)
		char:SetAttribute("Crit", 1)
		char:SetAttribute("Attacking",false)
	end)
end)
--character,canParry,canBlock,canAttack,stunned

local function is_player_alive(hum)
	if hum:GetState() == Enum.HumanoidStateType.Dead then
		return false
	else
		return true
	end
end
local function play_vfx(hitHumanoid, vfxsource, duration)
	local vfxclone = vfxsource:Clone()
	local vfxemitter = vfxclone:FindFirstChildOfClass("ParticleEmitter")
	vfxclone.Parent = hitHumanoid
	vfxclone.CFrame = hitHumanoid.Parent.HumanoidRootPart.CFrame
	vfxclone.Anchored = true
	task.delay(0.1,function()
		vfxemitter:Emit(1)
	end)
end
local function play_sfx(hitHumanoid,sfxsource,duration)
	local sfxclone = sfxsource:Clone()
	sfxclone.Parent = hitHumanoid
	sfxclone:Play()
	debris:AddItem(sfxclone, duration)
end


local function knockback(knockbackForce, targethrp,attackerhrp)
	local dir = (targethrp.Position - attackerhrp.Position).Unit
	targethrp.AssemblyLinearVelocity = (dir * knockbackForce) + Vector3.new(0, 5, 0)	
end
local function stun(target_humanoid:Humanoid,duration)
	if target_humanoid.Parent:GetAttribute("Stunned") == true then return end
	target_humanoid.Parent:SetAttribute("Stunned",true)
	local animator = target_humanoid:FindFirstChildOfClass("Animator") 
	local track = animator:LoadAnimation(animations.stun)
	track:Play()
	target_humanoid.WalkSpeed = 0
	target_humanoid.JumpPower = 0 
	task.delay(duration,function()
		target_humanoid.Parent:SetAttribute("Stunned",false)
		target_humanoid.WalkSpeed = 16
		target_humanoid.JumpPower = 50
	end)
end


local function is_crit(attacker)
	local critornot = math.random(1,100) <= attacker:GetAttribute("Crit")
	return critornot
end
local function crit_processor(attacker:Player,targethrp:Part)
	
	if is_crit(attacker) then
		play_sfx(targethrp,sfxs.crit,2)	
	end
end


local function calculate_defense(attacker,target)
	local attacker_strength = attacker:GetAttribute("Strength")
	local target_defense = target:GetAttribute("Defense")
	return 1 + ((attacker_strength-target_defense)/100)
end


local function normal(target_character:Model,attacker:Player)
	local attacker_character = attacker.Character
	local target_humanoid = target_character.Humanoid
	local targethrp = target_character.HumanoidRootPart
	local attackerhrp = attacker_character.HumanoidRootPart
	local knockback_modifier = attacker:GetAttribute("knockbackmodifier")
	local damage_modifier = attacker:GetAttribute("damagemodifier")
	crit_processor(attacker_character,targethrp)
	stun(target_humanoid,stuntime)
	knockback(attacker:GetAttribute("knockbackmodifier"),targethrp,attackerhrp)
	play_vfx(target_humanoid,vfxs.slash,0.6)
	play_sfx(target_humanoid,sfxs.slash,2)
	target_humanoid:TakeDamage(damage_modifier * calculate_defense(attacker_character,target_character))
end
local function blocked(target_character:Model,attacker:Player)
	local attacker_character = attacker.Character
	local target_humanoid = target_character.Humanoid
	local targethrp = target_character.HumanoidRootPart
	local attackerhrp = attacker_character.HumanoidRootPart
	local damage_modifier = attacker:GetAttribute("damagemodifier")
	crit_processor(attacker_character,targethrp)
	stun(target_humanoid,stuntime)
	knockback(attacker:GetAttribute("knockbackmodifier")/2,targethrp,attackerhrp)
	play_vfx(target_humanoid,vfxs.block,0.6)
	play_sfx(target_humanoid,sfxs.block,2)
	target_humanoid:TakeDamage((damage_modifier* calculate_defense(attacker_character,target_character))/2)
	
	if attacker:GetAttribute("combo") == 3 then
		target_humanoid:TakeDamage(damage_modifier)
		target_character:SetAttribute("Blocking", false)
	end
end
local function parry(target_humanoid:Humanoid)
	local animator = target_humanoid:FindFirstChildOfClass("Animator")
	local track = animator:LoadAnimation(animations.parry)
	track:Play()
	stun(target_humanoid,2)
	play_sfx(target_humanoid,sfxs.parry,2)
	play_vfx(target_humanoid,vfxs.parry,0.6)
end
local function  attack_processor(target_character:Model,attacker:Player)
	local attacker_character = attacker.Character
	local target_humanoid = target_character.Humanoid
	if target_character:GetAttribute("Blocking") == false and target_character:GetAttribute("Parrying") == false then
		normal(target_character,attacker)
	elseif target_character:GetAttribute("Blocking") == true  and target_character:GetAttribute("Parrying") == false then
		blocked(target_character,attacker)
	elseif target_character:GetAttribute("Parrying") == true then
		parry(target_humanoid)
	end
end


local function hitbox(attacker:Player)
	local attacker_character = attacker.Character
	local pos = attacker.Character.HumanoidRootPart.CFrame * CFrame.new(0,0,-5)
	local hit_targets = {}
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {attacker_character}
	local parts = workspace:GetPartBoundsInBox(pos,size,params)
	for i,v in pairs(parts) do
		local target_character = v:FindFirstAncestorWhichIsA("Model")
		if hit_targets[target_character] or not is_player_alive(target_character.Humanoid)  then continue end
		hit_targets[target_character] = true
		attack_processor(target_character,attacker)
	end
end
local function combo_data_processor(player:Player)
	local damage_modifier
	local knockback_modifier 
	if os.clock() - player:GetAttribute("lastcombotime") > resettime then
		player:SetAttribute("combo",1)
	end
	if player:GetAttribute("combo") > 3 then
		print("Reset")
		player:SetAttribute("combo",1) 
	end
	local combo = player:GetAttribute("combo")
	if combo == 1 then
		knockback_modifier = 20 
		damage_modifier = 10 
	elseif combo == 2 then
		knockback_modifier = 35
		damage_modifier = 15 
	elseif combo == 3 then
		knockback_modifier = 60
		damage_modifier = 20 
	end
	event:FireClient(player,combo)
	player:SetAttribute("combo",combo+1)
	player:SetAttribute("lastcombotime",os.clock())
	player:SetAttribute("knockbackmodifier",knockback_modifier)
	player:SetAttribute("damagemodifier",damage_modifier)
end
event.OnServerEvent:Connect(function(player)
	local attacker = player
	local attacker_character = attacker.Character
	
	if attacker_character:GetAttribute("Attacking") == true then return end
	attacker_character:SetAttribute("Attacking",true)
	
	combo_data_processor(attacker)
	hitbox(attacker)
	
	task.wait(0.4)
	attacker_character:SetAttribute("Attacking",false)
end)





local function block(plr, block)
	if plr.Character:GetAttribute("Attacking") == true then return end 
	if not block then
		plr.Character:SetAttribute("Blocking", false)
	else
		plr.Character:SetAttribute("Blocking", true)
		plr.Character:SetAttribute("Parrying", true)
		task.delay(parrywindow,function()
			plr.Character:SetAttribute("Parrying", false)
		end)
	end
end
blockevent.OnServerEvent:Connect(block)


playerserv.PlayerRemoving:Connect(function(removedplayer)
	combodata[removedplayer] = nil
end)
