local Xenon = script:FindFirstAncestor("Xenon")

local Promise = require(Xenon.Packages.Promise)

local Types = require(Xenon.Types)
local Place = require(Xenon.Place)
local Log = require(Xenon.Log)

local Http = require(script.Http)
local Error = require(script.Error)

local function generateId(): number
	return math.floor(math.random() * 10 ^ 9)
end

local Client = {}
Client.__index = Client

function Client.new(host: string, port: number, https: boolean)
	local self = setmetatable({}, Client)

	self.isSubscribed = false
	self.clientId = generateId()
	self.placeName = Place.Name
	self.host = host
	self.port = port
	self.https = https

	return self
end

function Client:getUrl(endpoint: string?): string
	local protocol = self.https and "https" or "http"
	return `{protocol}://{self.host}:{self.port}/{endpoint or ""}`
end

function Client:fetchDetails(): Promise.TypedPromise<Types.Project>
	Log.trace("Client request: details")

	local url = self:getUrl("details")

	return Http.get(url):andThen(function(response)
		return response:decode()
	end)
end

--- Lightweight probe used by background auto-connect so Studio connects quietly
--- the moment `xenon dev` or `xenon serve` starts without flashing Error UI.
function Client.probe(host: string, port: number | string, https: boolean): Promise.TypedPromise<boolean>
	local protocol = https and "https" or "http"
	local url = `{protocol}://{host}:{port}/details`

	return Http.get(url)
		:andThen(function()
			return true
		end)
		:catch(function()
			return false
		end)
end

function Client:subscribe(): Promise.Promise
	Log.trace("Client request: subscribe")

	local url = self:getUrl("subscribe")

	return Http.post(url, {
		clientId = self.clientId,
		name = self.placeName,
	})
		:andThen(function()
			self.isSubscribed = true
		end)
		:catch(function(err)
			if err == Error.Unknown then
				return Promise.reject(Error.new(Error.AlreadySubscribed, self.clientId))
			else
				return Promise.reject(err)
			end
		end)
end

function Client:unsubscribe(): Promise.Promise
	Log.trace("Client request: unsubscribe")

	local url = self:getUrl("unsubscribe")

	return Http.post(url, {
		clientId = self.clientId,
	})
		:andThen(function()
			self.isSubscribed = false
		end)
		:catch(function(err)
			if err == Error.Unknown then
				return Promise.reject(Error.new(Error.NotSubscribed, self.clientId))
			else
				return Promise.reject(err)
			end
		end)
end

function Client:getSnapshot(instance: Types.Ref?): Promise.TypedPromise<Types.AddedSnapshot>
	Log.trace("Client request: snapshot")

	local url = self:getUrl("snapshot")

	return Http.post(url, {
		instance = instance or buffer.create(16),
	}):andThen(function(response)
		return response:decode()
	end)
end

function Client:read(): Promise.TypedPromise<Types.Message>
	Log.trace("Client request: read")

	local url = self:getUrl("read")

	return Http.post(url, {
		clientId = self.clientId,
	})
		:andThen(function(response)
			return response:decode()
		end)
		:catch(function(err)
			if err == Error.Timedout then
				return self:read()
			else
				return Promise.reject(err)
			end
		end)
end

function Client:open(instance: Types.Ref, line: number): Promise.Promise
	Log.trace("Client request: open")

	local url = self:getUrl("open")

	return Http.post(url, {
		instance = instance,
		line = line,
	})
end

function Client:reportStatus(report: Types.ClientStatusReport): Promise.Promise
	Log.trace("Client request: client/status")

	local url = self:getUrl("client/status")

	return Http.post(url, report)
end

function Client:sendExecResult(result: Types.ExecResult): Promise.Promise
	Log.trace("Client request: client/exec-result")

	local url = self:getUrl("client/exec-result")

	return Http.post(url, result)
end

return Client
