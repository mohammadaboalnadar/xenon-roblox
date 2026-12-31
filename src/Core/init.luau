local ScriptEditorService = game:GetService("ScriptEditorService")

local Xenon = script:FindFirstAncestor("Xenon")

local Promise = require(Xenon.Packages.Promise)

local Client = require(Xenon.Client)
local Config = require(Xenon.Config)
local Place = require(Xenon.Place)
local Log = require(Xenon.Log)
local Util = require(Xenon.Util)
local Types = require(Xenon.Types)
local Executor = require(Xenon.Executor)
local SemVer = require(Xenon.SemVer)
local manifest = require(Xenon.manifest)
local equals = require(Xenon.Helpers.equals)

local Processor = require(script.Processor)
local Changes = require(script.Changes)
local Tree = require(script.Tree)
local Error = require(script.Error)

type PendingPromptState = {
	info: Types.PendingPromptInfo,
	resolve: (accepted: boolean) -> (),
}

local Core = {
	Status = {
		Disconnected = 0,
		Connecting = 1,
		Connected = 2,
		Disconnecting = 3,
	},
}
Core.__index = Core

function Core.new(host: string?, port: string?)
	local self = setmetatable({}, Core)

	self.project = nil
	self.rootInstances = {}
	self.connections = {}
	self.status = 0
	self.lastSync = os.clock()
	self.lastSyncUnix = os.time()
	self.lastSyncKind = "None"
	self.uiOpen = false
	self.reloadRequiredReason = nil :: string?
	self.pendingPrompt = nil :: PendingPromptState?

	self.tree = Tree.new()
	self.client = Client.new(host or Config:get("Host"), port or Config:get("Port"), Config:get("Https"))
	self.processor = Processor.new(self.tree, self.client)
	self.executor = Executor.new()

	self.__prompt = function(
		_message: string,
		_changes: Types.Changes?,
		_tree: any,
		_onDecision: ((boolean) -> ())?
	): boolean
		if _onDecision then
			_onDecision(true)
		end
		return true
	end
	self.__dismissPrompt = function() end
	self.__ready = function(_project: Types.Project) end
	self.__sync = function(_kind: Types.MessageKind, _data: any) end
	self.__reloadRequired = function(_data: Types.ReloadRequired) end
	self.__setUi = function(_open: boolean, _widget: string) end

	self:__handleOpenInEditor(Config:get("OpenInEditor"))

	table.insert(
		self.connections,
		Config:onChanged("OpenInEditor", function(enabled)
			self:__handleOpenInEditor(enabled)
		end)
	)

	return self
end

function Core:setUiOpenState(open: boolean)
	self.uiOpen = open
	if self.status == Core.Status.Connected then
		self:reportStatus()
	end
end

function Core:clearReloadRequired()
	self.reloadRequiredReason = nil
	if self.status == Core.Status.Connected then
		self:reportStatus()
	end
end

function Core:reportStatus()
	if not self.client.isSubscribed or self.status == Core.Status.Disconnecting then
		return
	end

	local stateName = if self.pendingPrompt
		then "Prompting"
		elseif self.status == Core.Status.Connected then "Connected"
		elseif self.status == Core.Status.Connecting then "Connecting"
		else "Disconnected"

	local report: Types.ClientStatusReport = {
		clientId = self.client.clientId,
		placeName = Place.Name,
		isFile = Place.IsFile,
		placeId = game.PlaceId,
		gameId = game.GameId,
		state = stateName,
		uiOpen = self.uiOpen,
		pendingPrompt = if self.pendingPrompt then self.pendingPrompt.info else nil,
		reloadRequired = self.reloadRequiredReason,
		pluginConfig = Config:getAllResolved(),
		lastSyncUnix = self.lastSyncUnix,
		lastSyncKind = self.lastSyncKind,
	}

	task.spawn(function()
		self.client:reportStatus(report):catch(function(err)
			Log.trace("Failed to report client status:", err)
		end)
	end)
end

function Core:resolvePendingPrompt(promptId: string?, accept: boolean): boolean
	local pending = self.pendingPrompt
	if not pending then
		return false
	end

	if promptId and promptId ~= "" and pending.info.id ~= promptId then
		return false
	end

	self.pendingPrompt = nil
	self.__dismissPrompt()
	pending.resolve(accept)
	self:reportStatus()
	return true
end

function Core:run(): Promise.Promise
	return Promise.new(function(_, reject)
		self.status = Core.Status.Connecting

		local initialSyncPriority = Config:get("InitialSyncPriority")

		Log.trace("Fetching server details..")

		local project = self.client:fetchDetails():expect()
		self.project = project

		self:__verifyProject(project, true):expect()

		Log.trace("Subscribing to the server queue..")

		self.client:subscribe():expect()

		Log.trace("Getting initial snapshot..")

		local snapshot = self.client:getSnapshot():expect()

		Log.trace("Initializing processor..")

		local changes = self.processor:init(snapshot, initialSyncPriority)

		if self.status ~= Core.Status.Connecting then
			return reject(Error.new(Error.Terminated))
		end

		for i, id in project.rootRefs do
			self.rootInstances[i] = self.tree:getInstance(id)
		end

		if initialSyncPriority == "Server" and changes:total() > 0 then
			Log.trace("Applying initial snapshot diff..")
			self:__verifyChangesBlocking(changes, true):expect()
			self.processor.write:applyChanges(changes, true)
		end

		self.status = Core.Status.Connected
		self.lastSync = os.clock()
		self.lastSyncUnix = os.time()
		self.lastSyncKind = initialSyncPriority
		self.__ready(project)
		self:reportStatus()

		Log.trace("Starting sync loop..")

		return self:__startSyncLoop():expect()
	end)
end

function Core:stop()
	Log.trace("Stopping Xenon core..")

	self.status = Core.Status.Disconnecting
	self.pendingPrompt = nil

	if self.client.isSubscribed then
		task.spawn(function()
			self.client:unsubscribe():catch(function(err)
				Log.debug("Failed to unsubscribe from the server", err)
			end)
		end)
	end

	Util.clean(self.connections)
end

function Core:onPrompt(callback: (
	message: string,
	changes: Types.Changes?,
	tree: any,
	onDecision: ((boolean) -> ())?
) -> boolean)
	self.__prompt = function(message, changes, _tree, onDecision)
		if self.status == Core.Status.Disconnecting then
			return false
		end

		return callback(message, changes, self.tree, onDecision)
	end
end

function Core:onDismissPrompt(callback: () -> ())
	self.__dismissPrompt = callback
end

function Core:onReady(callback: (project: Types.Project) -> ())
	self.__ready = function(project)
		if self.status == Core.Status.Disconnecting then
			return
		end

		return callback(project)
	end
end

function Core:onSync(callback: (kind: Types.MessageKind, data: any) -> ())
	self.__sync = function(kind, data)
		if self.status == Core.Status.Disconnecting then
			return
		end

		return callback(kind, data)
	end
end

function Core:onReloadRequired(callback: (data: Types.ReloadRequired) -> ())
	self.__reloadRequired = function(data)
		if self.status == Core.Status.Disconnecting then
			return
		end

		return callback(data)
	end
end

function Core:onSetUi(callback: (open: boolean, widget: string) -> ())
	self.__setUi = function(open, widget)
		if self.status == Core.Status.Disconnecting then
			return
		end

		return callback(open, widget)
	end
end

function Core.wasExitGraceful(err: Error.Error)
	return err == Error.GameId or err == Error.PlaceIds or err == Error.TooManyChanges or err == Error.Terminated
end

-- Internal functions

function Core:__verifyProject(project: Types.Project, initial: boolean?): Promise.Promise
	if not SemVer.parse(project.version):isCompatible(SemVer.parse(manifest.package.version)) then
		local err = Error.new(Error.Version, manifest.package.version, project.version)

		return Promise.reject(err)
	end

	-- Managed local .rbxl sessions started by `xenon dev` intentionally have GameId == 0 and PlaceId == 0.
	if Place.IsFile and project.isManagedLocal then
		return Promise.resolve()
	end

	if not self:__shouldPrompt(initial) then
		return Promise.resolve()
	end

	if project.gameId and project.gameId ~= game.GameId then
		local err = Error.new(Error.GameId, game.GameId, project.gameId)

		if not self.__prompt(err.message) then
			return Promise.reject(err)
		end
	end

	if #project.placeIds > 0 and not table.find(project.placeIds, game.PlaceId) then
		local err = Error.new(Error.PlaceIds, game.PlaceId, project.placeIds)

		if not self.__prompt(err.message) then
			return Promise.reject(err)
		end
	end

	return Promise.resolve()
end

function Core:__verifyChangesBlocking(changes: Types.Changes, initial: boolean?): Promise.Promise
	if not self:__shouldPrompt(initial) then
		return Promise.resolve()
	end

	if Changes.Total(changes) > Config:get("ChangesThreshold") then
		local err = Error.new(Error.TooManyChanges, #changes.additions, #changes.updates, #changes.removals)

		if not self.__prompt(err.message, changes) then
			return Promise.reject(err)
		end
	end

	return Promise.resolve()
end

--- Opens a confirmation prompt without blocking `Core:__startSyncLoop`, so either a human click
--- OR an agent calling `xenon_studio_approve_prompt` (`ResolvePrompt`) resolves it cleanly.
function Core:__promptChangesNonBlocking(changes: Types.Changes)
	local promptId = Util.generateGUID()
	local err = Error.new(Error.TooManyChanges, #changes.additions, #changes.updates, #changes.removals)

	local resolved = false
	local function finish(accepted: boolean)
		if resolved then
			return
		end
		resolved = true
		self.pendingPrompt = nil

		if accepted then
			self.processor.write:applyChanges(changes)
			self.lastSync = os.clock()
			self.lastSyncUnix = os.time()
			self.lastSyncKind = "Server"
			self.__sync("SyncChanges", changes)
		else
			Log.info("Pending changes prompt rejected.")
		end

		self:reportStatus()
	end

	self.pendingPrompt = {
		info = {
			id = promptId,
			kind = "TooManyChanges",
			message = err.message,
			additions = #changes.additions,
			updates = #changes.updates,
			removals = #changes.removals,
		},
		resolve = finish,
	}

	self:reportStatus()

	task.spawn(function()
		self.__prompt(err.message, changes, self.tree, function(accepted: boolean)
			self:resolvePendingPrompt(promptId, accepted)
		end)
	end)
end

function Core:__applyForceSync()
	Log.trace("Applying force sync from server snapshot..")

	-- Dismiss any pending prompt since force sync supersedes it
	if self.pendingPrompt then
		self.pendingPrompt = nil
		self.__dismissPrompt()
	end

	local snapshot = self.client:getSnapshot():expect()
	if not snapshot then
		return
	end

	local changes = self.processor:init(snapshot, "Server")
	if changes:total() > 0 then
		self.processor.write:applyChanges(changes, false)
	end

	self.lastSync = os.clock()
	self.lastSyncUnix = os.time()
	self.lastSyncKind = "Server"
	self.__sync("SyncChanges", changes)
	self:reportStatus()
end

function Core:__startSyncLoop()
	return Promise.new(function(resolve, reject)
		while self.status == Core.Status.Connected do
			local message = self.client:read():expect() :: Types.Message?

			if not message then
				continue
			end

			local kind = next(message) :: Types.MessageKind
			local data = message[kind] :: any

			Log.trace("Received message:", kind)

			if kind == "SyncChanges" then
				if self:__shouldPrompt(false) and Changes.Total(data) > Config:get("ChangesThreshold") then
					self:__promptChangesNonBlocking(data)
				else
					self.processor.write:applyChanges(data)
					self.lastSync = os.clock()
					self.lastSyncUnix = os.time()
					self.lastSyncKind = "Server"

					self.__sync(kind, data)
					self:reportStatus()
				end
			elseif kind == "SyncDetails" then
				self:__verifyProject(data):expect()

				if not equals(self.project.rootRefs, data.rootRefs) then
					self.rootInstances = {}

					for i, id in data.rootRefs do
						self.rootInstances[i] = self.tree:getInstance(id)
					end
				end

				self.project = data

				self.__sync(kind, data)
				self:reportStatus()
			elseif kind == "Rehydrate" then
				local snapshot = self.client:getSnapshot():expect()
				if snapshot then
					self.processor:rehydrate(snapshot)
				end
				self.lastSync = os.clock()
				self.lastSyncUnix = os.time()
				self.lastSyncKind = "Client"
				self.__sync(kind, data)
				self:reportStatus()
			elseif kind == "ReloadRequired" then
				Log.warn("Studio reload required:", data.reason)
				self.reloadRequiredReason = data.reason
				self.__reloadRequired(data)
				self:reportStatus()
			elseif kind == "ResolvePrompt" then
				self:resolvePendingPrompt(data.promptId, data.accept == true)
			elseif kind == "ForceSync" then
				self:__applyForceSync()
			elseif kind == "SetPluginConfig" then
				local setting = data.setting
				local level = (data.level or "Global") :: Config.Level
				if Config:hasSetting(setting) then
					if data.value == nil then
						Config:unset(setting :: Config.Setting, level)
					else
						Config:set(setting :: Config.Setting, data.value, level)
					end
					self:reportStatus()
				else
					Log.warn("Unknown plugin config setting requested via control API:", setting)
				end
			elseif kind == "SetPluginUi" then
				self.__setUi(data.open == true, data.widget or "main")
				self:reportStatus()
			elseif kind == "ExecuteCode" then
				self.executor:execute(data.code, data.requestId, function(result: Types.ExecResult)
					self.client:sendExecResult(result):catch(function(err)
						Log.warn("Failed to send exec result to server:", err)
					end)
				end)
			elseif kind == "Disconnect" then
				reject(Error.new(Error.Disconnected, data.message))
			else
				local err = Error.new(Error.UnknownEvent, kind, data)
				Log.warn(err)
			end
		end

		resolve()
	end)
end

function Core:__handleOpenInEditor(enabled: boolean)
	if not enabled then
		local connection = self.connections["openInEditor"]

		if connection then
			connection:Disconnect()
			self.connections["openInEditor"] = nil
		end

		return
	end

	self.connections["openInEditor"] = ScriptEditorService.TextDocumentDidOpen:Connect(function(document)
		if self.status ~= Core.Status.Connected then
			return
		end

		if document:IsCommandBar() then
			Log.trace("Document is a command bar, ignoring")
			return
		end

		local id = self.tree:getId(document:GetScript())

		if not id then
			Log.trace("Document is not synced by Xenon, ignoring")
			return
		end

		local line = document:GetSelectionStart()

		self.client
			:open(id, line)
			:andThen(function()
				document:CloseAsync()
			end)
			:catch(function(err)
				Log.debug("Failed to open document in editor:", err)
			end)
	end)
end

function Core:__shouldPrompt(initial: boolean?): boolean
	local mode = Config:get("DisplayPrompts")

	if mode == "Always" then
		return true
	elseif mode == "Initial" and initial then
		return true
	else
		return false
	end
end

return Core
