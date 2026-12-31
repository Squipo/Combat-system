--DISCORD:squipo_| ROBLOX:squipo_0
local item_database = require(script.Parent:WaitForChild("ItemDatabase"))


local replicated_storage = game:GetService("ReplicatedStorage")
local datastore_service = game:GetService("DataStoreService")
local inventory_data = datastore_service:GetDataStore("InventoryData020")


local gui_updater_event = replicated_storage:WaitForChild("Events"):WaitForChild("InventoryGuiUpdater")
local hotbar_updater_event = replicated_storage:WaitForChild("Events"):WaitForChild("HotbarUpdater")


local tools_folder = replicated_storage:WaitForChild("Tools")
local models_folder = replicated_storage:WaitForChild("Models")
local items_folder = workspace:WaitForChild("Items")


local master_table= {}

local inventory = {}
inventory.__index = inventory
function inventory.new(player)
	if player == nil or not player:IsA("Player") then return end-- check if player is a plyer and not nil to prevent orphaned inventory object
	local self = setmetatable({}, inventory)
	self.owner = player
	self.itemcount = 0
	self.max_inventory_space = 40
	self.current_hotbar = 0
	self.holding_item = nil
	self.hotbar = {}
	self.inv = {}
	self._save_version = 0 -- save version is used to check if the data is outdated, if the data is outdated, it will not be saved to prevent data loss
	self._loaded = false -- loaded is used to check if the data is loaded, if not loaded, dont save to prevent data loss
	self._dirty = false -- dirty is used to check if the data is updated, if not updated, dont save to avoid wasting data store budget
	self._skipped = false -- skipped is used to check if the data is skipped, if skipped, dont increase save version for reasons that are stated below
	self._saving = false -- used to prevent multiple save calls at once 
	master_table[player] = self
	return self
end
function inventory.Get(player)
	return master_table[player] -- return the inventory object of the player so outside script can access the methods without creating new object
end
function inventory:clear_inventory()
	while self._saving do
		task.wait(0.1)
	end
	if not self.owner then return end
	master_table[self.owner] = nil -- clear player's data from the master table upon leaving to prevent memory leak
	table.clear(self)
end





function inventory:save_inventory()
	if not self._loaded or not self._dirty or self._saving then return end -- in the case of the player's data not being properly loaded, function wont run in order to prevent from loading wrong data 
	-- or if the data is not updated dont save to avoid redundant saves
	self._saving = true
	self._dirty = false -- since the newly saved data is the latest version, set the dirty value to false so we can know if the data gets updated or else the data wont save
	local function serialize_data(old_data)
		if old_data and self._save_version < (old_data._save_version or 0) then
			return  
		end -- if the data is outdated, dont save to prevent overwriting the data, skipped is set to true because pcall wwill treat it as success even if it returns nil, so we prevent updating the save version below 
		return {
			hotbar = self.hotbar,
			inv = self.inv,
			itemcount = self.itemcount,
			max_inventory_space = self.max_inventory_space,
			current_hotbar = self.current_hotbar,
			_save_version = self._save_version + 1 -- increase the save version and attach the new save version to the data so the versions can later be checked to avoid loading outdated data
		}
	end
	for i = 1,5 do -- retry 5 times incase of save failure to safely save the data
		if not self.owner then self._saving = false return end -- if the player leaves that means the player is nil so return if the player's inventory object doesnt exist anymore
		local success,problem_or_result = pcall(function()
			inventory_data:UpdateAsync(self.owner.UserId,serialize_data) -- used update async in order to not overwrite the data if the player rejoins and the data is still in the cache
		end)
		if not success then 
			if i == 5 then
				self._dirty = true 
				continue
			end
			task.wait(7)-- wait 7 second before retrying to avoid throttling
		else 
			if problem_or_result._save_version == self._save_version then
				self._saving = false
				self._dirty = false
				return 
			end -- if the data was skipped, dont save the data for the same reason stated above
			self._save_version += 1 -- increase the save version in the memory so its synces with the saved data, or else it will deem auto saves as outdated
			break
		end
	end
	self._saving = false
end




local function load_data(self)	
	for i = 1,5 do -- retry 5 times incase of load failure to safely load the data
		if not self.owner then return end -- if the player leaves that means the player is nil so return if the player's inventory object doesnt exist anymore
		local success, data = pcall(function()
			return inventory_data:GetAsync(self.owner.UserId)
		end)
		if not success then 
			if i == 5 then
				continue
			end
			task.wait(7)  -- if the loading was unsuccessful, wait 7 seconds before retrying to avoid throttling
		else 
			self._loaded = true -- set the loaded to true so the script knows the data was correctly loaded and it can save it
			return data -- return data only if the loading was successful to avoid returning data before all retries
		end
	end
end
local function deserialize_loaded_data(self,data)
	self.hotbar = data.hotbar or {} -- incase of a new data being added, the entire data might turn into nil, so add fall back data to avoid it
	self.inv = data.inv or {}
	self.itemcount = data.itemcount or 0
	self.max_inventory_space = data.max_inventory_space or 40
	self.current_hotbar = data.current_hotbar or 0
	self._save_version = data._save_version or 0 -- track the versions to know if the data is outdated and avoid loading it
end

function inventory:load_inventory()
	local data = load_data(self)
	if not data or not self.owner then return end -- if the data is nil or empty that means all the attempts failed, so return to avoid loading nil data which will break it
	-- another reason is that it means its the first time the player has played, dont serialize anything since the constructor already does it
	deserialize_loaded_data(self,data) -- deserialize the data into our object so we can update it, use it, and show gui according to it
	gui_updater_event:FireClient(self.owner,self.inv) -- update the inventory ui of the player so their ui stays ynced with their data
	hotbar_updater_event:FireClient(self.owner,self.hotbar) -- same reason as stated above
end





local function item_id_validation(item_id:string?)
	if item_id == nil or type(item_id) ~= "string" then return end --if the item id is nil or not a string then return false to nil check it or spoof check it
	return true
end





local function can_stack_item(item,item_info)
	if item and item_info.equippable == true then -- if the item is equippable and in the inventory then it returns false to avoid stacking 
		return false
	end
	return true
end
local function add_item(self,item_id:string)
	self.inv[item_id].quantity += 1 -- increase the item's quantity so it can be stackable
	self.itemcount += 1 -- increase the item count so we can stop the player from getting more items then their inventory space
end
local function serialize_item(self,item,item_info)
	if item ~= nil then return end -- if item isnt nil then dont serialize it because it means the item is already in the inventory with its own table and doesnt need a new one
	self.inv[item_info.ID] = { -- key the items by id so they will be called easily and will be harder to exploit
		quantity = 0, -- start with 0 because the pick up item function adds 1 right when its called
		name = item_info.name,
		equippable = item_info.equippable,
		consumable = item_info.consumable,
		material = item_info.material,
		description = item_info.description,
	}
end
local function validate_and_get_item_info(self,item_id:string,item_model:Model?)
	if not item_id_validation(item_id) then return end -- validate the item id and return if invalid so getting item from database wont break
	if item_model == nil or not item_model:IsA("Model") or not item_model:IsDescendantOf(items_folder) or not (item_model.Name == item_id) then return end -- if the item model is not a model then return to block spoofed instances
	if self.itemcount >= self.max_inventory_space then return end -- if the player has max inventory space then return so the player doesnt go past their inventory limit
	local item_info = item_database.get_item(item_id)
	if not item_info then return end -- if the item is not found in the database then return nil so serializing the item's info wont break
	return item_info
end
function inventory:pick_up_item(item_id:string,item_model:Model)
	local item_info = validate_and_get_item_info(self,item_id,item_model)
	if item_info == nil then return end -- return if the validation function returned nil for reasons stated above
	local item = self.inv[item_id] 
	if not can_stack_item(item,item_info) then return end -- since the function already checks if the item is in the inventory , return if its not stackable to avoid increasing the item's quantity
	serialize_item(self,item,item_info) -- serialize the items into its own unique table so editing the table wont edit the database as well
	add_item(self,item_info.ID) -- update item and quantity count to keep track of the items in the inventory
	item_model:Destroy() -- remove from workspace so other players cant duplicate the item
	gui_updater_event:FireClient(self.owner,self.inv) -- send the updated inventory to the player so their ui stay synced
	self._dirty = true -- set this value to true so we know the data has been updated and it should be saved
end


local function clone_model(self,item_model:Model,item_id:string,player_position:Vector3)
	local clone = item_model:Clone()
	clone.Parent = items_folder -- parent the clone to the items folder for organization
	clone.Name = item_id -- set the name of the clone to the item id for easier tracking
	clone:PivotTo(CFrame.new(player_position + Vector3.new(0,0,-5))) -- move the clone to the player's position + 5 studs in front of the player to prevent physic collsions
end
local function remove_item_from_inventory(self,item,item_id)
	item.quantity -= 1 -- decrease the quantity of the item by 1 to decrease the amount of the item in the inventory
	if item.quantity <= 0 then
		self.inv[item_id] = nil -- if the item quantity is less than or equal to 0 then remove the item from the inventory because the player literally doesnt have the item anymore
	end
	self.itemcount -= 1 -- decrease the item count by 1 to decrease the amount of items in the inventory and to accurately know if the player has reached max inventory space
end
local function player_root_part_validation(self)
	local character = self.owner.Character
	if character == nil then return  end -- if the character is not found then return so getting the player's humanoid root part wont break it
	local player_humanoid_root_part = character:FindFirstChild("HumanoidRootPart")
	if player_humanoid_root_part == nil then return end -- if the root part is not found then return to avoid runtime error
	return player_humanoid_root_part
end
local function valid_and_get_item(self,item_id:string)
	if not item_id_validation(item_id) then return end -- return to avoid breaking getting the item data
	local item = item_database.get_item(item_id) 
	if not item then return end --check if the item variable returned nil and stop the function if it did to block spoof calls
	local inv_item = self.inv[item_id]
	if not inv_item then return end -- if the item is not found in the inventory then return nil to nil check it in the functions below so checking if its equippable wont break
	return inv_item
end
function inventory:drop_item(item_id:string)
	local inv_item = valid_and_get_item(self,item_id)
	if inv_item == nil then return end -- if its nil then that means the item isnt valid, return for the same reasons stated above
	local item_model = models_folder:FindFirstChild(item_id)
	if item_model == nil then return end -- if the item model is not found then return so the clone model function wont break
	local player_humanoid_root_part = player_root_part_validation(self)
	if player_humanoid_root_part == nil then return end -- if the player's root part is not found then return so getting its postion wont break
	if inv_item.equippable == true and self.hotbar[item_id] then 
		self:unequip_item(item_id) -- if the player has equipped the item then unequip it or the player will be able to use it even if they dont have it in their inventory
	end

	clone_model(self,item_model,item_id,player_humanoid_root_part.Position) -- clone the model and put it in workplace so the item wont be deleted forever
	remove_item_from_inventory(self,inv_item,item_id) -- remove the item from the inventory and update the item count so they cant use it or the player will be able to dupe it
	gui_updater_event:FireClient(self.owner,self.inv) -- update the gui to keep it synced with the data
	self._dirty = true -- as the inventory has changed it is now dirty and needs to be saved
end





local function validate_and_get_humanoid(self)
	local character = self.owner.Character
	if character == nil then return end -- if the character is not found then return so getting its humanoid wont break
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then return end -- if the humanoid is not found then return so using the humanoid's methods wont break
	return humanoid
end
local function validate_and_get_tool(self,hotbar_item_id:string)
	local item = self.hotbar[hotbar_item_id]
	if item == nil  then return end -- if the item isnt in hotbar then that means it cant be interacted with in the hotbar, return to block spoofed calls
	local item_tool = tools_folder:FindFirstChild(hotbar_item_id)
	if item_tool == nil then return end -- if the tool is nil return so it can be nil checked and blocked
	if not item_tool:IsA("Tool") then return end -- if the tool is not a tool then return to block spoofed calls
	return item_tool
end
local function equip_tool(self,item_tool:Tool,humanoid:Humanoid)
	self.holding_item = item_tool.Name -- set the holding item to the tool so we can know if the player want to swap or unequip a tool
	local tool_clone = item_tool:Clone()
	tool_clone.Parent = self.owner.Backpack -- parent it to the player's backpack so it can be equipped
	humanoid:EquipTool(tool_clone) -- equip the tool so the player can use it 
end
local function unequip_tool(self,humanoid:Humanoid)
	humanoid:UnequipTools() -- as the player wants to unequip their tool, unequip it so they wont be able to use it
	local tool = self.owner.Backpack:FindFirstChild(self.holding_item)
	if tool == nil then self.holding_item = nil return end -- if the tool isnt even in the backpack then return to block spoofed calls
	tool:Destroy() -- remove the tool from the backpack to prevent memory leaks
	self.holding_item = nil -- set the holding item to nil so when player clicks the hotbar it will equip the tool instead of attempting to swap tool
	--which will prevent it from being deleted from the backpack
end
local function swap_tool(self,item_tool:Tool,humanoid:Humanoid)
	if not item_tool then return end
	humanoid:UnequipTools() -- unequip the tool so it'll be moved to backpack and later be deleted to prevent memory leak
	local backpack_tool = self.owner.Backpack:FindFirstChild(self.holding_item)
	if backpack_tool then backpack_tool:Destroy()  end 
	-- destroy the tool from the backpack to avoid memory leak
	local tool_clone = item_tool:Clone()
	tool_clone.Parent = self.owner.Backpack
	humanoid:EquipTool(tool_clone) -- equip the newly cloned tool to the humanoid so the player will be able to use the swapped tool
	self.holding_item = item_tool.Name -- set the tool's name(id) set it to holding item so when the player wants to unequip or swap, the tool will easily be able to be tracked
end
function inventory:hotbar_functionality(hotbar_item_id:string)
	if not item_id_validation(hotbar_item_id) then return end
	local item_tool = validate_and_get_tool(self,hotbar_item_id)
	if item_tool == nil then return end -- if the tool is nil then return so trying to equip or unequip it on humaoid wont break
	local humanoid = validate_and_get_humanoid(self)
	if humanoid == nil then return end -- if the humanoid is nil then return so trying to equip or unequip the tool on the humanoid wont break

	if self.holding_item == nil then
		equip_tool(self,item_tool,humanoid)
	elseif self.holding_item and self.holding_item == hotbar_item_id then
		unequip_tool(self,humanoid)
	elseif self.holding_item and self.holding_item ~= hotbar_item_id then
		swap_tool(self,item_tool,humanoid)
	end
end





local max_hotbar = 4
local function check_inventory_for_equippable(self,item_id:string)
	local item = self.inv[item_id]
	if item == nil or not item.equippable or item.quantity <= 0 then return end-- check it the item is in the inventory and its quantity to prevent spoofed calls
	return item
end
local function validate_and_get_item(self,item_id:string)
	if not item_id_validation(item_id) then return end -- check if the item id is a string and not nil so checking it for equippable wont break
	local item = check_inventory_for_equippable(self,item_id) 
	if item == nil  then return end -- check if the item is equippable to make sure it has a tool so equipping it wont break 
	if self.current_hotbar >= max_hotbar then return end -- if the hotbar exceeds the max hotbar then return to prevent equipping more tools and bugging the ui
	return item
end
function inventory:equip_item(item_id:string)
	local item = validate_and_get_item(self,item_id)
	if item == nil then return end -- if the item came out nil it means that the item is not in the inventory or the item is not equippable return for the reasons stated above
	if self.hotbar[item_id] then return end
	self.current_hotbar += 1 -- increase the current hotbar so it can be stopped when items in hotbar exceeds the max limit
	self.hotbar[item_id] = item -- reference the item in the inventory to the hotbar so the ui can easily be updated
	hotbar_updater_event:FireClient(self.owner,self.hotbar) -- fire the hotbar updater event to update the hotbar ui and keep it synced with the data
	self._dirty = true -- set the value to true because the hotbar data is dirty and needs to be saved
end


local function unequip_guard(self,item_id:string)
	local inv_item = self.inv[item_id]
	if inv_item == nil  then return end -- check if the item is in inventory to prevent spoofed calls
	local item = check_inventory_for_equippable(self,item_id)
	if item == nil  then return end -- return if the item is not equippable because that means the item doesnt have a tool and unequip will break
	return true 
end
function inventory:unequip_item(item_id:string)
	if item_id_validation(item_id) == nil then return end -- if item is not a string or is nil return so unequip guard function wont break
	if unequip_guard(self,item_id) == nil then return end -- if the item is not in the inventory or the item is not equippable return for the reasons stated above
	local item = self.hotbar[item_id]
	if item == nil then return end  -- check if the item is in hotbar to prevent spoofed calls
	if self.holding_item == item_id then
		local humanoid = validate_and_get_humanoid(self)
		if humanoid == nil then return end -- check if the humanoid is nil to prevent the unequip tool function from breaking
		unequip_tool(self,humanoid) -- if the player is holding it run the function to unequip the item so they wont be able to use the item thats not in their hotbar and prevent duping
	end
	self.current_hotbar -= 1 -- decrease the current items in hotbar by 1 so it will be synced with the currents items in hotbar
	self.hotbar[item_id] = nil -- remove the item from hotbar's table so the hotbar ui can be updated properly  and the player wont be able to use it
	hotbar_updater_event:FireClient(self.owner,self.hotbar) -- fire the hotbar updater event to update the hotbar ui and keep it synced with the data
	self._dirty = true -- set the value to true because the hotbar data is dirty and needs to be saved
end





local function check_inventory_for_usable(item)
	if not item.consumable or item.quantity <= 0 then return false end -- check the item's quantity and whether its in inventory to prevent spoof calls
	-- check if the item is concumable so trying to use its function wont break it
	return true
end

function inventory:use_item(item_id:string)
	if not item_id_validation(item_id) then return end -- check if the item id is a string or nil to prevent spoof calls
	local item = self.inv[item_id]
	if item == nil  then return end -- if item is nil then return bor remove item from inventory function will break
	if not check_inventory_for_usable(item) then return end -- return if the item is not consumable for the reasons stated above
	local item_info = item_database.get_item(item_id)
	if item_info == nil then return end -- check if the item exists in the database so calling its use function wont break
	if type(item_info.Use) ~= "function" then
		return
	end
	item_info.Use(self.owner)
	remove_item_from_inventory(self,item,item_id) -- as the item is consumed, remove it from inventory to prevent infinite uses
	gui_updater_event:FireClient(self.owner,self.inv) -- fire the gui updater event to update the inventory ui and keep it synced with the data
	self._dirty = true -- set the value to true because the inventory data is dirty and needs to be saved
end
return inventory
