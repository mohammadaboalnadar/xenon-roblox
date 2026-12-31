local Xenon = script:FindFirstAncestor("Xenon")

local Dom = require(Xenon.Lib.Dom)

local Log = require(Xenon.Log)
local Util = require(Xenon.Util)
local Types = require(Xenon.Types)
local Config = require(Xenon.Config)
local equals = require(Xenon.Helpers.equals)

local Error = require(script.Parent.Error)
local Changes = require(script.Parent.Changes)

local WriteProcessor = require(script.Write)

local function isPackageDescendant(instance: Instance): boolean
	repeat
		if instance:FindFirstChildWhichIsA("PackageLink") then
			return true
		end

		instance = instance.Parent or game
	until instance == game

	return false
end

local Processor = {}
Processor.__index = Processor

function Processor.new(tree, client)
	local self = {
		tree = tree,
		write = WriteProcessor.new(tree, client),
	}

	return setmetatable(self, Processor)
end

function Processor:init(snapshot: Types.Snapshot, initialSyncPriority: string): Types.Changes
	Log.trace("Hydrating initial snapshot..")

	self:hydrate(snapshot, game)

	if initialSyncPriority == "None" then
		return Changes.new()
	end

	Log.trace("Diffing initial snapshot..")

	local changes = Changes.new()

	for _, child in snapshot.children do
		changes:join(self:diff(child, snapshot.id))
	end

	if not Config:get("OverridePackages") then
		local temp = {}

		for _, item in changes.additions do
			local instance = self.tree:getInstance(item.parent)

			if instance and isPackageDescendant(instance) then
				table.insert(temp, item)
			end
		end

		for i, item in temp do
			table.remove(changes.additions, table.find(changes.additions, item))
			temp[i] = nil
		end

		for _, item in changes.updates do
			local instance = self.tree:getInstance(item.id)

			if instance and isPackageDescendant(instance) then
				table.insert(temp, item)
			end
		end

		for i, item in temp do
			table.remove(changes.updates, table.find(changes.updates, item))
			temp[i] = nil
		end

		for _, instance in changes.removals do
			if isPackageDescendant(instance) then
				table.insert(temp, instance)
			end
		end

		for i, instance in temp do
			table.remove(changes.removals, table.find(changes.removals, instance))
			temp[i] = nil
		end
	end

	return changes
end

function Processor:rehydrate(snapshot: Types.Snapshot)
	Log.trace("Rehydrating tree IDs non-destructively..")
	self.tree:clear()
	self:hydrate(snapshot, game)
end

function Processor:hydrate(snapshot: Types.Snapshot, instance: Instance)
	self.tree:insertInstance(instance, snapshot.id, snapshot.meta)

	local children = instance:GetChildren()
	local hydrated = table.create(#children, false)

	for _, snapshotChild in snapshot.children do
		for index, child in children do
			if hydrated[index] then
				continue
			end

			if child.Name == snapshotChild.name and child.ClassName == snapshotChild.class then
				self:hydrate(snapshotChild, child)
				hydrated[index] = true
				break
			end
		end
	end
end

function Processor:diff(snapshot: Types.Snapshot, parent: Types.Ref): Types.Changes
	local changes = Changes.new()

	local instance = self.tree:getInstance(snapshot.id)

	-- Check if snapshot is new
	if not instance then
		changes:add(snapshot, parent)
		return changes
	end

	-- Diff properties, find updated ones
	local updatedProperties = {}

	for property, value in snapshot.properties do
		if property == "ArgonEmpty" then
			continue
		end

		local readSuccess, instanceValue = Dom.readProperty(instance, property)

		if not readSuccess then
			local err = Error.new(Error.ReadFailed, property, instance, instanceValue.kind)
			Log.warn(err)

			continue
		end

		local decodeSuccess, snapshotValue = Dom.EncodedValue.decode(value)

		if not decodeSuccess then
			local err = Error.new(Error.DecodeFailed, property, value)
			Log.warn(err)

			continue
		end

		if type(snapshotValue) == "table" and snapshotValue.__xenonRef ~= nil then
			local targetInstance = if type(snapshotValue.__xenonRef) == "buffer"
				then self.tree:getInstance(snapshotValue.__xenonRef)
				else nil
			if instanceValue ~= targetInstance then
				updatedProperties[property] = value
			end
			continue
		end

		if not equals(instanceValue, snapshotValue) then
			updatedProperties[property] = value
		end
	end

	if next(updatedProperties) then
		changes:update({
			id = snapshot.id,
			properties = updatedProperties,
			meta = snapshot.meta and snapshot.meta.binarySource and snapshot.meta or nil,
		})
	end

	-- Diff snapshot children, find new ones
	for _, child in snapshot.children do
		local childInstance = self.tree:getInstance(child.id)

		if not childInstance then
			changes:add(child, snapshot.id)
		end
	end

	-- Diff instance children, find removed ones
	for _, child in instance:GetChildren() do
		local childId = self.tree:getId(child)

		if childId then
			local childSnapshot = Util.find(snapshot.children, function(childSnap)
				return equals(childSnap.id, childId)
			end)

			if childSnapshot then
				changes:join(self:diff(childSnapshot, snapshot.id))
			end
		elseif not (snapshot.meta.keepUnknowns or Config:get("KeepUnknowns")) and Dom.isCreatable(child.ClassName) then
			changes:remove(child)
		end
	end

	return changes
end

return Processor
