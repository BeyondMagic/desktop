# João V. Farias © BeyondMagic <beyondmagic@mail.ru> 2026

# Just get the names themselves.
def "nu-complete old-packages" []: string -> list<string> {
	$in
	null

	ls /var/cache/pacman/pkg/*.zst
	| get name
}

# Downgrade package.
export def downgrade [
	package: string@'nu-complete old-packages' # Version and name of the package.
]: nothing -> any {
	main [
		-U
		$package
	]
}

# Install packages in system.
export def add [
	--ignore: list<string> # Names of packages to ignore.
	--skip-pgp-check # Skip PGP check of packages.
	...packages: string # Names of the packages.
]: nothing -> any {
	mut args = [
		-S
		...$packages
	]

	if $skip_pgp_check {
		$args = $args ++ [ --mflags "--skippgpcheck" ]
	}


	if not ($ignore | is-empty) {
		let ignore_parsed = $ignore
			| par-each {
				[ --ignore ] ++ [ $in ]
			}
			| flatten

		$args = $args ++ $ignore_parsed
	}

	main $args
}

# Remove all packages.
export def remove [
	...packages: string # Names of the packages.
]: nothing -> any {
	main [
		-R
		...$packages
	]
}

# List files of a package.
export def list-paths [
	package: string # Name of the package.
	--long = true # Get all available columns for each entry (slower; columns are platform-dependent).
]: nothing -> table<any> {

	main [
		-Ql $package
	] | lines | par-each {|item|
		# Split name of package and path
		let data = $item
			| split row ' ' --number 2
		
		ls --long=$long --directory $data.1
		| first
	}
}

# List all packages of the system.
export def list []: nothing -> any {
	main [ -Q ]
	| detect columns --no-headers
	| rename 'name' 'version'
}

# Clean all packages old files from the system.
export def clean []: nothing -> any {
	main [ -Scc ]
}

# Upgrade all packages.
export def upgrade [
	--ignore: list<string> # Names of packages to ignore.
	--refresh = true # Refresh packages database.
	--force-refresh = false # Force-refrsh database.
] : nothing -> nothing {
	mut args = [ -Su ]

	if $force_refresh {
		$args = $args ++ [ -yy ]
	} else if $refresh {
		$args = $args ++ [ -y ]
	}

	if not ($ignore | is-empty) {
		let ignore_parsed = $ignore
			| par-each {
				[ --ignore ] ++ [ $in ]
			}
			| flatten

		$args = $args ++ $ignore_parsed
	}

	main $args
}

# The command itself for the package manager.
# See yay manual(1).
#
# yay is a package manager that follows Arch package protocols.
def main [
	arguments: list<string> # Arguments to pass for it.
]: nothing -> any {
	^yay ...$arguments
}
