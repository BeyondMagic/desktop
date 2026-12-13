---@diagnostic disable: undefined-global

-- --------------------------------------------------------------------------
-- Layer rules
-- --------------------------------------------------------------------------
hl.layer_rule({
	name = "wayfreeze",
	match = { namespace = "^wayfreeze$" },
	no_anim = true,
	blur = false,
})
