#!/usr/bin/env -S nu --stdin
#
# João V. Farias © BeyondMagic <beyondmagic@mail.ru> 2026

const LOCAL_FS_TYPES = [
	ext4
	btrfs
	xfs
	f2fs
	vfat
	exfat
	ntfs
	ntfs3
	tmpfs
	zfs
	fuseblk
]

# Discover existing FreeDesktop XDG trash directories (home + local mounts).
def trash-dirs []: nothing -> table<dir: path, mount: string> {
	let xdg_data = ($env.XDG_DATA_HOME? | default ($env.HOME | path join ".local/share"))
	let home_trash = {
		dir: ($xdg_data | path join "Trash")
		mount: "/"
	}

	let uid = try {
		open --raw /proc/self/status
		| lines
		| where { $in starts-with "Uid:" }
		| first
		| split row "\t"
		| get 1
	} catch {
		^id -u | str trim
	}
	let volume_trashes = (
		open --raw /proc/mounts
		| lines
		| each {|line|
			let cols = ($line | split row " ")
			let fs_type = ($cols | get --optional 2 | default "")
			if $fs_type in $LOCAL_FS_TYPES {
				$cols | get --optional 1 | default "" | str replace --all '\040' ' '
			}
		}
		| compact
		| uniq
		| each {|mount|
			[
				{ dir: ($mount | path join $".Trash-($uid)"), mount: $mount }
				{ dir: ($mount | path join ".Trash" $uid), mount: $mount }
			]
		}
		| flatten
	)

	[ $home_trash ...$volume_trashes ]
	| uniq-by dir
	| where { ($in.dir | path type) == "dir" }
}

# Parse a single .trashinfo file into { datetime, original, path, size, _type }, or null if missing.
def parse-trashinfo [
	info_file: path
	trash_dir: path
	mount: string
	file_map: record
]: nothing -> any {
	let name = ($info_file | path basename | str substring 0..<(-10))
	let meta = ($file_map | get --optional $name)

	if ($meta | is-empty) {
		return null
	}

	let trashed = ($trash_dir | path join "files" $name)
	let content = (try { open --raw $info_file | lines } catch { [] })

	mut raw_path = ""
	mut raw_date = ""
	for line in $content {
		if ($line starts-with "Path=") {
			$raw_path = ($line | str substring 5..)
		} else if ($line starts-with "DeletionDate=") {
			$raw_date = ($line | str substring 13..)
		}
	}
	let raw_path = $raw_path
	let raw_date = $raw_date

	let decoded = (try { $raw_path | url decode } catch { $raw_path })
	let original = if ($decoded | is-empty) {
		""
	} else if ($decoded starts-with "/") {
		$decoded
	} else {
		$mount | path join $decoded
	}

	let deleted_at = (try { $raw_date | into datetime } catch { null })

	{
		datetime: $deleted_at
		original: $original
		path: $trashed
		size: $meta.size
		_type: $meta.type
	}
}

# List trashed files with deletion time, original path, trashed path, and size.
export def list [
	--sizes # Compute recursive physical disk usage for directories via `du`.
]: nothing -> any {
	let data = (
		trash-dirs
		| each {|entry|
			let info_dir = ($entry.dir | path join "info")
			let files_dir = ($entry.dir | path join "files")
			if ($info_dir | path type) != "dir" or ($files_dir | path type) != "dir" {
				return []
			}

			let file_rows = (try { ls --all $files_dir | select name type size } catch { [] })
			if ($file_rows | is-empty) {
				return []
			}

			let file_map = (
				$file_rows
				| each {|f| { k: ($f.name | path basename), v: { type: $f.type, size: $f.size } } }
				| transpose --header-row --as-record
			)

			let info_files = (
				try {
					ls --all $info_dir
					| where name ends-with ".trashinfo"
					| get name
				} catch {
					[]
				}
			)

			$info_files | par-each {|info_file|
				parse-trashinfo $info_file $entry.dir $entry.mount $file_map
			}
		}
		| flatten
		| compact
	)

	if ($data | is-empty) {
		return []
	}

	if not $sizes {
		return ($data | reject _type | sort-by datetime --reverse)
	}

	$data
	| par-each {|row|
		let size = if $row._type == "dir" {
			try { du $row.path | get 0.physical } catch { $row.size }
		} else {
			$row.size
		}
		$row | update size $size | reject _type
	}
	| sort-by size --reverse
}

# Derive the `.trashinfo` path corresponding to a trashed item path under `.../files/<name>`.
def trashinfo-path [trashed: path]: nothing -> path {
	$trashed | path dirname | path dirname | path join "info" $"($trashed | path basename).trashinfo"
}

# Strip trailing slashes while preserving filesystem root `/`.
def strip-trailing-slashes []: string -> string {
	let s = $in
	if $s == "/" { $s } else { $s | str replace --regex '/+$' '' }
}

# Match a target name, original path, or trashed path against `trash list` entries.
def resolve-restore-candidates [
	target: string
	items: table
]: nothing -> table {
	let clean = ($target | strip-trailing-slashes)
	let expanded = ($clean | path expand --no-symlink | strip-trailing-slashes)

	let exact = ($items | where {|row|
		(
			$row.original == $expanded
			or $row.original == $clean
			or $row.path == $expanded
			or $row.path == $clean
		)
	})

	if ($exact | is-not-empty) {
		return $exact
	}

	if not ($clean | str contains "/") {
		return ($items | where {|row|
			(
				($row.original | path basename) == $clean
				or ($row.path | path basename) == $clean
			)
		})
	}

	[]
}

# Choose a trashed item interactively when multiple candidates exist or no target was given.
def pick-restore-candidate [
	items: table
	prompt: string
]: nothing -> list<any> {
	let chosen = ($items | input list --fuzzy --display {|row|
		let ts = if ($row.datetime? | is-not-empty) {
			$row.datetime | format date '%Y-%m-%d %H:%M:%S'
		} else {
			"unknown"
		}
		$"($row.original)  \(($row.size)\)  ($ts)"
	} $prompt)

	if ($chosen | is-empty) { [] } else { [ $chosen ] }
}

# Restore one or more trashed files back to their original path (or `--into`).
export def restore [
	target?: string # File name, original path, or trashed path to restore.
	--into: path    # Restore into a directory or to a custom file path instead of the original path.
	--force (-f)    # Overwrite destination if it already exists.
	--all (-a)      # Restore all matches without prompting when multiple entries match.
	--dry-run (-n)  # Return the restore plan without moving anything.
]: any -> any {
	let piped = $in
	let piped_type = ($piped | describe)
	let from_pipe = ($piped_type != "nothing")

	if $from_pipe and ($target | is-not-empty) {
		error make { msg: "Provide either piped items or a target argument, not both." }
	}

	let candidates = if $from_pipe {
		let rows = if ($piped_type | str starts-with "record") {
			[ $piped ]
		} else if $piped_type == "string" {
			resolve-restore-candidates $piped (list)
		} else if ($piped_type | str starts-with "list<string>") {
			let items = (list)
			$piped | each {|t|
				let found = (resolve-restore-candidates $t $items)
				if ($found | is-empty) {
					error make { msg: $"No matching item found in trash: ($t)" }
				}
				$found
			} | flatten
		} else {
			$piped
		}

		for row in $rows {
			if ($row.path? | is-empty) {
				error make { msg: "Piped rows must include a `path` column (e.g. from `trash list`)." }
			}
		}

		$rows
	} else if ($target | is-not-empty) {
		let items = (list)
		let matches = (resolve-restore-candidates $target $items)

		if ($matches | is-empty) {
			error make { msg: $"No matching item found in trash: ($target)" }
		}

		if ($matches | length) == 1 or $all or $dry_run {
			$matches
		} else if (is-terminal --stdin) {
			pick-restore-candidate $matches $"Multiple trash entries match '($target)'; pick one to restore:"
		} else {
			let options = ($matches | each {|r| $"  ($r.original) \(($r.path)\)" } | str join "\n")
			error make { msg: $"Multiple trash entries match '($target)'. Pass --all or a specific path:\n($options)" }
		}
	} else {
		let items = (list)
		if ($items | is-empty) {
			if $dry_run { return [] }
			return
		}

		if $all or $dry_run {
			$items
		} else if (is-terminal --stdin) {
			pick-restore-candidate $items "Select trashed item to restore:"
		} else {
			error make { msg: "Specify a target, pass --all, or pipe rows from `trash list`." }
		}
	}

	if ($candidates | is-empty) {
		if $dry_run { return [] }
		return
	}

	let into_is_dir = if ($into | is-not-empty) {
		let into_expanded = ($into | path expand --no-symlink | strip-trailing-slashes)
		(($into_expanded | path type) == "dir") or ($into | str ends-with "/")
	} else {
		false
	}

	if ($into | is-not-empty) and (not $into_is_dir) and (($candidates | length) > 1) {
		error make { msg: $"Cannot restore multiple items to single file path: ($into) \(pass a directory ending in `/` or an existing directory\)" }
	}

	# Validate and build the full plan before touching the filesystem.
	let plan = ($candidates | each {|row|
		let trashed = ($row.path | strip-trailing-slashes)
		if ($trashed | path type | is-empty) {
			error make { msg: $"Trashed file does not exist: ($trashed)" }
		}

		let original = ($row.original? | default "")
		let destination = if ($into | is-not-empty) {
			let into_clean = ($into | path expand --no-symlink | strip-trailing-slashes)
			if $into_is_dir {
				let leaf = if ($original | is-not-empty) {
					$original | path basename
				} else {
					$trashed | path basename
				}
				$into_clean | path join $leaf
			} else {
				$into_clean
			}
		} else {
			if ($original | is-empty) {
				error make { msg: $"Trash entry ($trashed) has no original path; pass --into to specify a destination." }
			}
			$original | strip-trailing-slashes
		}

		if $destination == $trashed {
			error make { msg: $"Destination is identical to trashed path: ($destination)" }
		}

		if not $force and ($destination | path type | is-not-empty) {
			error make { msg: $"Destination already exists: ($destination) \(use --force to overwrite\)" }
		}

		{
			datetime: ($row.datetime? | default null)
			size: ($row.size? | default null)
			original: $original
			destination: $destination
			path: $trashed
			info: (trashinfo-path $trashed)
		}
	})

	let dup_dests = ($plan | group-by destination | transpose dest rows | where { ($in.rows | length) > 1 } | get dest)
	if ($dup_dests | is-not-empty) {
		error make { msg: $"Multiple items resolve to the same destination: ($dup_dests | str join ', ')" }
	}

	if $dry_run {
		return ($plan | select datetime size original destination path)
	}

	$plan | each {|item|
		let parent = ($item.destination | path dirname)
		if ($parent | path type | is-empty) {
			mkdir $parent
		}

		if $force and ($item.destination | path type | is-not-empty) {
			^rm -rf -- $item.destination
		}

		let mv_res = (^mv -T -- $item.path $item.destination | complete)
		if $mv_res.exit_code != 0 {
			error make { msg: $"Failed to restore ($item.path) to ($item.destination): ($mv_res.stderr | str trim)" }
		}

		if ($item.info | path type | is-not-empty) {
			^rm -f -- $item.info
		}

		{
			datetime: $item.datetime
			size: $item.size
			original: $item.original
			destination: $item.destination
		}
	}
}

# Permanently delete trashed files (all, older than a duration, or piped from `list`).
export def clear [
	--force (-f)           # Delete without asking for confirmation.
	--older-than: duration # Only delete items deleted at least this long ago.
	--dry-run (-n)         # Return matching items without deleting them.
]: any -> any {
	let piped = $in
	let from_pipe = (($piped | describe) != "nothing")

	mut targets = if $from_pipe {
		$piped
	} else {
		list
	}

	if ($older_than | is-not-empty) {
		let cutoff = ((date now) - $older_than)
		$targets = ($targets | where {|row|
			($row.datetime? | is-not-empty) and ($row.datetime <= $cutoff)
		})
	}

	let full_clear = (not $from_pipe) and ($older_than | is-empty)
	let has_orphans = if $full_clear and ($targets | is-empty) {
		(trash-dirs | any {|entry|
			let has_sub = ([ "files" "info" ] | any {|sub|
				let dir = ($entry.dir | path join $sub)
				($dir | path type) == "dir" and (try { ls --all $dir | is-not-empty } catch { false })
			})
			let has_ds = (($entry.dir | path join "directorysizes" | path type) == "file")
			$has_sub or $has_ds
		})
	} else {
		false
	}

	if ($targets | is-empty) and not $has_orphans {
		if $dry_run {
			return []
		}
		return
	}

	if $dry_run {
		return $targets
	}

	if not $force {
		let count = ($targets | length)
		let sizes = ($targets | get --optional size | compact)
		let size_suffix = if ($sizes | is-not-empty) {
			$" \(($sizes | math sum)\)"
		} else {
			""
		}
		let prompt = if $has_orphans {
			"Permanently clear orphaned trash entries? [y/N]: "
		} else {
			$"Permanently delete ($count) trashed item\(s\)($size_suffix)? [y/N]: "
		}
		let answer = (input $prompt | str trim | str lowercase)
		if $answer not-in [ "y" "yes" ] {
			print "Aborted."
			return
		}
	}

	if $full_clear {
		for entry in (trash-dirs) {
			for sub in [ "files" "info" ] {
				let dir = ($entry.dir | path join $sub)
				if ($dir | path type) == "dir" {
					let leftover = (try { ls --all $dir | get name } catch { [] })
					if ($leftover | is-not-empty) {
						$leftover | chunks 200 | each {|batch| ^rm -rf ...$batch } | ignore
					}
				}
			}

			let dirsizes = ($entry.dir | path join "directorysizes")
			if ($dirsizes | path type) == "file" {
				^rm -f $dirsizes
			}
		}
	} else {
		$targets
		| each {|row|
			let trashed = $row.path
			let info_file = (trashinfo-path $trashed)
			[ $trashed $info_file ]
		}
		| flatten
		| chunks 200
		| each {|batch| ^rm -rf ...$batch }
		| ignore
	}
}
