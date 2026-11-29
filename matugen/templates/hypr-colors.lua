-- Written by matugen (Sunbird). Window borders follow the theme colours.
-- Loaded from hypr/sunbird.lua and applied live after every colour change.
hl.config({ general = {
    col = {
        active_border   = { colors = { "rgba({{colors.primary.default.hex_stripped}}ee)", "rgba({{colors.tertiary.default.hex_stripped}}ee)" }, angle = 45 },
        inactive_border = "rgba({{colors.outline_variant.default.hex_stripped}}99)",
    },
},
group = {
        col = {
            border_active          = { colors = { "rgba({{colors.primary.default.hex_stripped}}ee)", "rgba({{colors.tertiary.default.hex_stripped}}ee)" }, angle = 45 },
            border_inactive        = "rgba({{colors.outline_variant.default.hex_stripped}}99)",
            border_locked_active   = "rgba({{colors.tertiary.default.hex_stripped}}ee)",
            border_locked_inactive = "rgba({{colors.outline_variant.default.hex_stripped}}99)",
        },
        groupbar = {
            text_color                 = "rgba({{colors.on_primary.default.hex_stripped}}ff)",
            text_color_inactive        = "rgba({{colors.on_surface_variant.default.hex_stripped}}ee)",
            text_color_locked_active   = "rgba({{colors.on_tertiary.default.hex_stripped}}ff)",
            text_color_locked_inactive = "rgba({{colors.on_surface_variant.default.hex_stripped}}ee)",
            col = {
                active          = "rgba({{colors.primary.default.hex_stripped}}ee)",
                inactive        = "rgba({{colors.surface_container.default.hex_stripped}}cc)",
                locked_active   = "rgba({{colors.tertiary.default.hex_stripped}}ee)",
                locked_inactive = "rgba({{colors.surface_container.default.hex_stripped}}cc)",
            },
        },
    },
})
