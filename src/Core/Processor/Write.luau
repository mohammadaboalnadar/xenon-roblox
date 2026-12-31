local Xenon = script:FindFirstAncestor("Xenon")

local Dom = require(Xenon.Lib.Dom)

local Log = require(Xenon.Log)
local Types = require(Xenon.Types)
local Config = require(Xenon.Config)

local equals = require(Xenon.Helpers.equals)
local setWaypoint = require(Xenon.Helpers.setWaypoint)

local Error = require(script.Parent.Parent.Error)

local MESH_RELOAD_PROPERTIES = { "MeshContent", "InitialSize" }

type PendingRefWrite = {
	instance: Instance,
	property: string,
	targetRef: Types.Ref | boolean,
}

local function isRefSentinel(value: any): boolean
	return type(value) == "table" and value.__xenonRef ~= nil
end

local function isEmptyRef(ref: any): boolean
	if type(ref) ~= "buffer" then
		return true
	end
	for i = 0, buffer.len(ref) - 1 do
		if buffer.readu8(ref, i) ~= 0 then
			return false
		end
	end
	return true
end

local function loadBinaryAsset(path: string): Instance?
	local success, asset = pcall(function()
		return game:GetObjects("rbxasset://xenon/" .. path)[1]
	end)

	if not success or not asset then
		local err = Error.new(Error.BinaryLoadFailed, asset or path)
		Log.warn(err)

		return nil
	end

	return asset
end

local function shouldReloadBinaryAsset(instance: Instance, properties: Types.Properties?): boolean
	if not properties then
		return false
	end

	if instance:IsA("PartOperation") then
		-- CSG geometry changes require reloading the temporary .rbxm asset
		return properties["PhysicsData"] ~= nil
			or properties["MeshData"] ~= nil
			or properties["MeshData2"] ~= nil
			or properties["SolidModelContent"] ~= nil
			or properties["AssetId"] ~= nil
	end

	if not instance:IsA("MeshPart") then
		return false
	end

	for _, property in MESH_RELOAD_PROPERTIES do
		local value = properties[property]

		if not value then
			continue
		end

		local decodeSuccess, snapshotValue = Dom.EncodedValue.decode(value)

		if not decodeSuccess then
			local err = Error.new(Error.DecodeFailed, property, value)
			Log.warn(err)

			continue
		end

		property = property == "InitialSize" and "MeshSize" or property

		if not equals((instance :: any)[property], snapshotValue) then
			return true
		end
	end

	return false
end

local function findChild(parent: Instance, name: string, class: string): Instance?
	for _, child in parent:GetChildren() do
		if child.Name == name and child.ClassName == class then
			return child
		end
	end

	return nil
end

local function warnNotCreatable(class: string)
	local err = Error.new(Error.NotCreatable, class)

	if class == "PackageLink" and not Config:get("OverridePackages") then
		Log.info(err)
	else
		Log.warn(err)
	end
end

local WriteProcessor = {}
WriteProcessor.__index = WriteProcessor

function WriteProcessor.new(tree, client)
	return setmetatable({
		tree = tree,
		client = client,
	}, WriteProcessor)
end

function WriteProcessor:applyChanges(changes: Types.Changes, initial: boolean?)
	Log.trace("Applying changes..")

	setWaypoint("Sync")

	local pendingRefs: { PendingRefWrite } = {}

	-- Pass 1: apply additions, updates, and removals, deferring Ref properties
	for _, snapshot in changes.additions do
		self:applyAddition(snapshot, initial, false, pendingRefs)
	end

	for _, snapshot in changes.updates do
		self:applyUpdate(snapshot, initial, pendingRefs)
	end

	for _, object in changes.removals do
		self:applyRemoval(object, initial)
	end

	-- Pass 2: resolve all deferred Ref properties now that all added instances exist in self.tree
	self:__flushPendingRefs(pendingRefs)

	if initial then
		setWaypoint("Initial Sync")
	end
end

function WriteProcessor:__flushPendingRefs(pendingRefs: { PendingRefWrite })
	for _, item in pendingRefs do
		local targetInstance: Instance? = nil

		if type(item.targetRef) == "buffer" and not isEmptyRef(item.targetRef) then
			targetInstance = self.tree:getInstance(item.targetRef)
		end

		local writeSuccess, reason = Dom.writeProperty(item.instance, item.property, targetInstance)

		if not writeSuccess then
			local err = Error.new(Error.WriteFailed, item.property, item.instance, reason.kind)
			Log.warn(err)
		end
	end
end

function WriteProcessor:applyAddition(
	snapshot: Types.AddedSnapshot,
	initial: boolean?,
	skipExisting: boolean?,
	pendingRefs: { PendingRefWrite }?
): Instance?
	Log.trace("Applying addition of", snapshot)

	local localPending = pendingRefs or {}

	local parent = self.tree:getInstance(snapshot.parent)

	if not parent then
		if Config:get("LiveHydrate") then
			local addedSnapshot = self.client:getSnapshot(snapshot.parent):expect()

			if addedSnapshot then
				parent = self:applyAddition(addedSnapshot, initial, true, localPending)
				skipExisting = true

				Log.info("Live hydrated parent:", parent)
			end
		end

		if not parent then
			local err = Error.new(Error.NoInstanceAdd, snapshot)
			Log.warn(err)

			return
		end
	end

	if skipExisting then
		local existing = findChild(parent, snapshot.name, snapshot.class)

		if existing then
			self.tree:insertInstance(existing, snapshot.id, snapshot.meta)
			return existing
		end
	end

	local instance
	local isService = false

	if snapshot.meta and snapshot.meta.binarySource then
		instance = loadBinaryAsset(snapshot.meta.binarySource)

		if not instance then
			return
		end
	elseif Dom.isCreatable(snapshot.class) then
		instance = Instance.new(snapshot.class)
	elseif parent == game then
		local service = game:FindFirstChildOfClass(snapshot.class)

		if service then
			instance = service
			isService = true
		else
			local err = Error.new(Error.HydrationFailed, snapshot)
			Log.warn(err)

			return
		end
	else
		warnNotCreatable(snapshot.class)
		return
	end

	instance.Name = snapshot.name

	for property, value in snapshot.properties do
		if property == "ArgonEmpty" then
			continue
		end

		local decodeSuccess, decodedValue = Dom.EncodedValue.decode(value)

		if not decodeSuccess then
			local err = Error.new(Error.DecodeFailed, property, value)
			Log.warn(err)

			continue
		end

		if isRefSentinel(decodedValue) then
			table.insert(localPending, {
				instance = instance,
				property = property,
				targetRef = decodedValue.__xenonRef,
			})
			continue
		end

		local writeSuccess, reason = Dom.writeProperty(instance, property, decodedValue)

		if not writeSuccess then
			local err = Error.new(Error.WriteFailed, property, instance, reason.kind)
			Log.warn(err)
		end
	end

	if not isService then
		instance.Parent = parent
	end

	self.tree:insertInstance(instance, snapshot.id, snapshot.meta)

	for _, child in snapshot.children do
		child.parent = snapshot.id
		self:applyAddition(child, initial, false, localPending)
	end

	if not pendingRefs then
		self:__flushPendingRefs(localPending)
	end

	if not initial then
		setWaypoint("Add", instance.Name)
	end

	return instance
end

function WriteProcessor:applyUpdate(
	snapshot: Types.UpdatedSnapshot,
	initial: boolean?,
	pendingRefs: { PendingRefWrite }?
): Instance?
	Log.trace("Applying update of", snapshot)

	local localPending = pendingRefs or {}
	local instance = self.tree:getInstance(snapshot.id)

	if not instance then
		if Config:get("LiveHydrate") then
			local addedSnapshot = self.client:getSnapshot(snapshot.id):expect()

			if addedSnapshot then
				-- Pass skipExisting=true so we attach to an existing Studio instance (e.g. created before Ctrl+S)
				instance = self:applyAddition(addedSnapshot, initial, true, localPending)
				Log.info("Live hydrated instance:", instance)
			end
		end

		if not instance then
			local err = Error.new(Error.NoInstanceUpdate, snapshot)
			Log.warn(err)

			return
		end
	end

	local defaultProperties

	if snapshot.meta then
		local meta = self.tree:getMeta(snapshot.id)

		if
			meta
			and meta.keepUnknowns ~= snapshot.meta.keepUnknowns
			and (not snapshot.meta.keepUnknowns and not Config:get("KeepUnknowns"))
		then
			for _, child in instance:GetChildren() do
				if self.tree:getId(child) then
					continue
				end

				self:applyRemoval(child)
			end
		end

		self.tree:updateMeta(snapshot.id, snapshot.meta)
	end

	if
		snapshot.class
		or (snapshot.meta and snapshot.meta.binarySource and shouldReloadBinaryAsset(instance, snapshot.properties))
	then
		local newInstance

		if snapshot.meta and snapshot.meta.binarySource then
			newInstance = loadBinaryAsset(snapshot.meta.binarySource :: string)

			if not newInstance then
				return
			end

			defaultProperties = Dom.getDefaultProperties(newInstance.ClassName)
		else
			if not Dom.isCreatable(snapshot.class) then
				warnNotCreatable(snapshot.class)
				return
			end

			newInstance = Instance.new(snapshot.class)
			defaultProperties = Dom.getDefaultProperties(snapshot.class)
		end

		newInstance.Name = instance.Name

		for property in defaultProperties do
			local readSuccess, instanceValue = Dom.readProperty(instance, property)

			if readSuccess then
				local writeSuccess, reason = Dom.writeProperty(newInstance, property, instanceValue)

				if not writeSuccess then
					local err = Error.new(Error.WriteFailed, property, newInstance, reason.kind)
					Log.warn(err)
				end
			end
		end

		for _, child in instance:GetChildren() do
			child.Parent = newInstance
		end

		newInstance.Parent = instance.Parent
		instance.Parent = nil

		self.tree:updateInstance(snapshot.id, newInstance)

		instance = newInstance
	end

	if snapshot.name then
		instance.Name = snapshot.name
	end

	if snapshot.properties then
		for property, value in snapshot.properties do
			if property == "ArgonEmpty" then
				continue
			end

			local decodeSuccess, decodedValue = Dom.EncodedValue.decode(value)

			if not decodeSuccess then
				local err = Error.new(Error.DecodeFailed, property, value)
				Log.warn(err)

				continue
			end

			if isRefSentinel(decodedValue) then
				table.insert(localPending, {
					instance = instance,
					property = property,
					targetRef = decodedValue.__xenonRef,
				})
				continue
			end

			local writeSuccess, reason = Dom.writeProperty(instance, property, decodedValue)

			if not writeSuccess then
				local err = Error.new(Error.WriteFailed, property, instance, reason.kind)
				Log.warn(err)
			end
		end
	end

	if not pendingRefs then
		self:__flushPendingRefs(localPending)
	end

	if not initial then
		setWaypoint("Update", instance.Name)
	end

	return instance
end

function WriteProcessor:applyRemoval(object: Types.Ref | Instance, initial: boolean?): Instance?
	Log.trace("Applying removal of", object)

	if typeof(object) == "Instance" then
		if not Dom.isCreatable(object.ClassName) then
			return
		end

		self.tree:removeByInstance(object)
		object.Parent = nil
	else
		local instance = self.tree:getInstance(object)

		if not instance then
			local err = Error.new(Error.NoInstanceRemove, object)
			Log.warn(err)

			return
		end

		if not Dom.isCreatable(instance.ClassName) then
			local err = Error.new(Error.NotRemovable, instance.ClassName)
			Log.warn(err)

			return
		end

		self.tree:removeById(object)
		instance.Parent = nil

		object = instance
	end

	if not initial then
		setWaypoint("Remove", (object :: Instance).Name)
	end

	return object
end

return WriteProcessor
