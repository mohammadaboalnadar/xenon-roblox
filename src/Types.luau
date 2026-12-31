-- General structs

export type Ref = buffer
export type ClassName = string

export type Properties = {
	[string]: any,
}

export type Meta = {
	keepUnknowns: boolean,
	binarySource: string?,
}

-- Snapshots

export type Snapshot = {
	id: Ref,
	meta: Meta,
	name: string,
	class: ClassName,
	properties: Properties,
	children: { Snapshot },
}

export type AddedSnapshot = {
	id: Ref,
	meta: Meta,
	parent: Ref,
	name: string,
	class: ClassName,
	properties: Properties,
	children: { Snapshot },
}

export type UpdatedSnapshot = {
	id: Ref,
	meta: Meta?,
	name: string?,
	class: ClassName?,
	properties: Properties?,
}

-- Other structs

export type Changes = {
	additions: { AddedSnapshot },
	updates: { UpdatedSnapshot },
	removals: { Ref | Instance },
}

export type Project = {
	name: string,
	version: string,
	gameId: number?,
	placeIds: { number },
	rootRefs: { Ref },
	isManagedLocal: boolean?,
}

export type Rehydrate = {
	reason: string,
}

export type ReloadRequired = {
	reason: string,
	affectedPaths: { string },
}

export type ResolvePrompt = {
	promptId: string?,
	accept: boolean,
}

export type ForceSync = {
	reason: string,
}

export type SetPluginConfig = {
	setting: string,
	value: any?,
	level: string,
}

export type SetPluginUi = {
	open: boolean,
	widget: string,
}

export type ExecuteCode = {
	code: string,
	requestId: string?,
}

export type Disconnect = {
	message: string,
}

export type PendingPromptInfo = {
	id: string,
	kind: string,
	message: string,
	additions: number,
	updates: number,
	removals: number,
}

export type ClientStatusReport = {
	clientId: number,
	placeName: string,
	isFile: boolean,
	placeId: number,
	gameId: number,
	state: string,
	uiOpen: boolean,
	pendingPrompt: PendingPromptInfo?,
	reloadRequired: string?,
	pluginConfig: { [string]: any },
	lastSyncUnix: number,
	lastSyncKind: string,
}

export type ExecResult = {
	requestId: string,
	ok: boolean,
	returns: { string },
	logs: { string },
	error: string?,
}

-- Messages

export type Message =
	SyncChanges
	| SyncDetails
	| RehydrateMessage
	| ReloadRequiredMessage
	| ResolvePromptMessage
	| ForceSyncMessage
	| SetPluginConfigMessage
	| SetPluginUiMessage
	| ExecuteCodeMessage
	| DisconnectMessage

export type MessageKind =
	"SyncChanges"
	| "SyncDetails"
	| "Rehydrate"
	| "ReloadRequired"
	| "ResolvePrompt"
	| "ForceSync"
	| "SetPluginConfig"
	| "SetPluginUi"
	| "ExecuteCode"
	| "Disconnect"

export type SyncChanges = {
	SyncChanges: Changes,
}

export type SyncDetails = {
	SyncDetails: Project,
}

export type RehydrateMessage = {
	Rehydrate: Rehydrate,
}

export type ReloadRequiredMessage = {
	ReloadRequired: ReloadRequired,
}

export type ResolvePromptMessage = {
	ResolvePrompt: ResolvePrompt,
}

export type ForceSyncMessage = {
	ForceSync: ForceSync,
}

export type SetPluginConfigMessage = {
	SetPluginConfig: SetPluginConfig,
}

export type SetPluginUiMessage = {
	SetPluginUi: SetPluginUi,
}

export type ExecuteCodeMessage = {
	ExecuteCode: ExecuteCode,
}

export type DisconnectMessage = {
	Disconnect: Disconnect,
}

return nil
