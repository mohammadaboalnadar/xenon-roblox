local Xenon = script:FindFirstAncestor("Xenon")

local Log = require(Xenon.Log)
local Types = require(Xenon.Types)

local setWaypoint = require(Xenon.Helpers.setWaypoint)

local function stringifyArgs(...): string
	local n = select("#", ...)
	local parts = table.create(n)
	for i = 1, n do
		parts[i] = tostring(select(i, ...))
	end
	return table.concat(parts, "\t")
end

local Executor = {}
Executor.__index = Executor

function Executor.new()
	return setmetatable({
		thread = nil,
	}, Executor)
end

function Executor:execute(code: string, requestId: string?, onComplete: ((Types.ExecResult) -> ())?)
	if self.thread then
		task.cancel(self.thread)
		self.thread = nil
	end

	self.thread = task.spawn(function()
		local logs: { string } = {}
		local returns: { string } = {}
		local ok = false
		local errMsg: string? = nil

		local fn, compileErr = loadstring(code)

		if not fn then
			errMsg = `Compile error: {tostring(compileErr)}`
			Log.warn("Failed to compile Luau code:", errMsg)
		else
			-- Capture print/warn while still forwarding to Roblox Studio Output
			local baseEnv = getfenv(fn)
			local captureEnv = setmetatable({
				print = function(...)
					local line = stringifyArgs(...)
					table.insert(logs, line)
					print(...)
				end,
				warn = function(...)
					local line = "[warn] " .. stringifyArgs(...)
					table.insert(logs, line)
					warn(...)
				end,
			}, {
				__index = baseEnv,
				__newindex = baseEnv,
			})
			setfenv(fn, captureEnv)

			setWaypoint("Execute")
			local packed = table.pack(xpcall(fn, debug.traceback))
			setWaypoint("Execute")

			ok = packed[1] == true
			if ok then
				for i = 2, packed.n do
					table.insert(returns, tostring(packed[i]))
				end
				Log.trace("Executed code successfully")
			else
				errMsg = tostring(packed[2])
				Log.warn("Failed to execute code:", errMsg)
			end
		end

		if onComplete and requestId then
			onComplete({
				requestId = requestId,
				ok = ok,
				returns = returns,
				logs = logs,
				error = errMsg,
			})
		end

		self.thread = nil
	end)
end

return Executor
