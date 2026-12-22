-- Lists script errors from the LogService history of the attached DataModel.
-- Studio plugin noise lines are ignored. Works in a Server or Client play DataModel.
local LogService = game:GetService("LogService")
local ignored = { "Failed to load plugin", "Assistant plugin", "ContentId" }
local function isIgnored(message)
	for _, text in ipairs(ignored) do
		if string.find(message, text, 1, true) then
			return true
		end
	end
	return false
end
local errors = {}
local totalErrors = 0
for _, entry in ipairs(LogService:GetLogHistory()) do
	if entry.messageType == Enum.MessageType.MessageError then
		totalErrors = totalErrors + 1
		if not isIgnored(entry.message) then
			table.insert(errors, entry.message)
		end
	end
end
return string.format(
	"rawErrors=%d scriptErrors=%d %s",
	totalErrors,
	#errors,
	#errors == 0 and "-> NO_SCRIPT_ERRORS" or ("-> " .. table.concat(errors, " || "))
)
