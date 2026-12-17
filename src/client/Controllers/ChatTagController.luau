--!strict
-- VIP and Supporter chat names (D7): a player whose BoostTag attribute is set
-- (the server sets it from their passes) gets the tag before their name in
-- the chat, in gold. Closed-alpha testers (W5) get [Alpha] too. Display only.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")

local ChatTagController = {}

local GOLD = "#FFC840"
local MINT = "#6FD8B0"
local LILAC = "#B89CFF"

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
		-- W5 (Emile approved 2026-12-17): closed-alpha testers
		local alpha = sender ~= nil and sender:GetAttribute("Alpha") == true
		if (type(tag) ~= "string" or tag == "") and not alpha then
			return nil
		end
		local prefix = message.PrefixText
		if type(tag) == "string" and tag ~= "" then
			prefix = string.format('<font color="%s">%s</font> %s', colour, escape(tag), prefix)
		end
		if alpha then
			prefix = string.format('<font color="%s">[Alpha]</font> %s', LILAC, prefix)
		end
		local props = Instance.new("TextChatMessageProperties")
		props.PrefixText = prefix
		return props
	end
end

return ChatTagController
