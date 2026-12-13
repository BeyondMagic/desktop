#!/usr/bin/env -S nu --stdin
#
# João Farias © BeyondMagic <beyondmagic@mail.ru> 2026

use fork.nu

export def main [
	--type: string # Type of action to perform: 'in', 'out', 'reset', 'screenshot'.
	--difference: float = 0.15 # Difference percentage for zooming in or out.
]: nothing -> any {

	let current = run-external hyprctl getoption cursor:zoom_factor '-j'
		| from json
		| get float

	# Determine the zoom action based on the input type
	let zoom = match $type {
		'in' => ($current + $difference),
		'out' => (
			[
				($current - $difference)
				(1.0)
			] | math max
		),
		'reset' => (1.0),
		'screenshot' => {
			# Escape `$` as `\$` because `fork.nu` passes the closure body inside double quotes to `sh -c`.
			fork { ^wayfreeze --after-freeze-cmd 'set -e; trap "killall wayfreeze 2>/dev/null || true" EXIT; GEOM=\$(slurp); IMG=\$(grim -g "\$GEOM" - | base64); killall wayfreeze; echo "\$IMG" | base64 -d | tensaku -f - --disable-notifications --copy-command wl-copy' }
			sleep 0.25sec
			1.0
		},
		_ => {
			let type_span = (metadata $type).span

			error make {
				msg: "Invalid type: $type. Use 'in', 'out', 'reset', or 'screenshot'."
				label: {
					text: "Here is the invalid type:"
					span: $type_span
				}
			}

		}
	}

	let zoom = $zoom | math round --precision 3

	run-external hyprctl eval $"hl.config\({ [\"cursor.zoom_factor\"] = ($zoom) }\)"
}
