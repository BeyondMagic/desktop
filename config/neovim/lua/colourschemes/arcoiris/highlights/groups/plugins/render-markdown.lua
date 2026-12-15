return {
	-- Headings
	RenderMarkdownH1 = { fg = COLOUR.red_3, bold = true },
	RenderMarkdownH2 = { fg = COLOUR.orange_0, bold = true },
	RenderMarkdownH3 = { fg = COLOUR.yellow_0, bold = true },
	RenderMarkdownH4 = { fg = COLOUR.green_5, bold = true },
	RenderMarkdownH5 = { fg = COLOUR.blue_3, bold = true },
	RenderMarkdownH6 = { fg = COLOUR.violet_1, bold = true },

	RenderMarkdownH1Bg = { fg = COLOUR.red_3, bg = COLOUR.bg_2, bold = true },
	RenderMarkdownH2Bg = { fg = COLOUR.orange_0, bg = COLOUR.bg_2, bold = true },
	RenderMarkdownH3Bg = { fg = COLOUR.yellow_0, bg = COLOUR.bg_2, bold = true },
	RenderMarkdownH4Bg = { fg = COLOUR.green_5, bg = COLOUR.bg_2, bold = true },
	RenderMarkdownH5Bg = { fg = COLOUR.blue_3, bg = COLOUR.bg_2, bold = true },
	RenderMarkdownH6Bg = { fg = COLOUR.violet_1, bg = COLOUR.bg_2, bold = true },

	-- Code
	RenderMarkdownCode = { bg = COLOUR.bg_3 },
	RenderMarkdownCodeInfo = { fg = COLOUR.blue_4, bg = COLOUR.bg_3, italic = true },
	RenderMarkdownCodeBorder = { fg = COLOUR.fg_6, bg = COLOUR.bg_3 },
	RenderMarkdownCodeFallback = { fg = COLOUR.fg_0, bg = COLOUR.bg_3 },
	RenderMarkdownCodeInline = { fg = COLOUR.green_4, bg = COLOUR.bg_2 },
	RenderMarkdownInlineHighlight = { fg = COLOUR.yellow_1, bg = COLOUR.bg_2 },

	-- Block quotes
	RenderMarkdownQuote = { fg = COLOUR.fg_3 },
	RenderMarkdownQuote1 = { fg = COLOUR.blue_3 },
	RenderMarkdownQuote2 = { fg = COLOUR.green_5 },
	RenderMarkdownQuote3 = { fg = COLOUR.yellow_1 },
	RenderMarkdownQuote4 = { fg = COLOUR.orange_2 },
	RenderMarkdownQuote5 = { fg = COLOUR.red_3 },
	RenderMarkdownQuote6 = { fg = COLOUR.violet_1 },

	-- General
	RenderMarkdownBullet = { fg = COLOUR.blue_2 },
	RenderMarkdownDash = { fg = COLOUR.fg_5 },
	RenderMarkdownSign = { bg = "none" },
	RenderMarkdownMath = { fg = COLOUR.violet_1 },
	RenderMarkdownIndent = { fg = COLOUR.fg_6 },
	RenderMarkdownHtmlComment = { fg = COLOUR.fg_5, italic = true },

	-- Links
	RenderMarkdownLink = { fg = COLOUR.blue_1 },
	RenderMarkdownLinkTitle = { fg = COLOUR.blue_3, underline = true },
	RenderMarkdownWikiLink = { fg = COLOUR.violet_0, underline = true },

	-- Checkboxes
	RenderMarkdownUnchecked = { fg = COLOUR.fg_3 },
	RenderMarkdownChecked = { fg = COLOUR.green_1, bold = true },
	RenderMarkdownTodo = { fg = COLOUR.orange_2, bold = true },

	-- Pipe tables
	RenderMarkdownTableHead = { fg = COLOUR.blue_3, bold = true },
	RenderMarkdownTableRow = { fg = COLOUR.fg_2 },

	-- Callouts
	RenderMarkdownSuccess = { fg = COLOUR.green_1, bold = true },
	RenderMarkdownInfo = { fg = COLOUR.blue_2, bold = true },
	RenderMarkdownHint = { fg = COLOUR.violet_1, bold = true },
	RenderMarkdownWarn = { fg = COLOUR.yellow_0, bold = true },
	RenderMarkdownError = { fg = COLOUR.red_1, bold = true },
}
