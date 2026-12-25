# João V. Farias © BeyondMagic <beyondmagic@mail.ru> 2026

use ./dir-history.nu

# Initialize the PWD hook as an empty list if it doesn't exist.
$env.config.hooks.env_change.PWD = $env.config.hooks.env_change.PWD? | default []

# Hook: record every directory change via the shared dir-history module.
$env.config.hooks.env_change.PWD ++= [{|before, after|
	if ($after | is-empty) {
		return
	}

	dir-history record $after
}]
