--!strict
-- VIP and Supporter chat names (D7): a player whose BoostTag attribute is set
-- (the server sets it from their passes) gets the tag before their name in
-- the chat, in gold. Display only.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")

local ChatTagController = {}

local GOLD = "#FFC840"
local MINT = "#6FD8B0"

local function escape(text: string): string
	return (
		string.gsub(text, "[<>&\"']", {
			["<"] = "&lt;",
			[">"] = "&gt;",
			["&"] = "&amp;",
			['"'] = "&quot;",
			["'"] = "&apos;",
		})
	)
end

function ChatTagController.start()
	TextChatService.OnIncomingMessage = function(message: TextChatMessage): TextChatMessageProperties?
		local source = message.TextSource
		local sender = source and Players:GetPlayerByUserId(source.UserId)
		local tag = sender and sender:GetAttribute("BoostTag")
		local colour = GOLD
		if type(tag) ~= "string" or tag == "" then
			-- D42: the Sky Explorer title for finding every Plaza Easter egg
			tag = sender and sender:GetAttribute("PlazaTitle")
			colour = MINT
		end
		if type(tag) ~= "string" or tag == "" then
			return nil
		end
		local props = Instance.new("TextChatMessageProperties")
		props.PrefixText =
			string.format('<font color="%s">%s</font> %s', colour, escape(tag), message.PrefixText)
		return props
	end
end

return ChatTagController
