# João V. Farias © BeyondMagic <beyondmagic@mail.ru> 2026

export const DIR_HISTORY_MAX = 5000
const DIR_HISTORY_STALE_AGE = 30day
const DIR_HISTORY_DEDUP_WINDOW = 5sec
const LOCK_TIMEOUT = 1sec
const LOCK_STALE_AGE = 10sec

# ANSI colour shortcuts
const A = {
	reset:   "\e[0m"
	 dim:	 "\e[2m"
	 green:   "\e[32m"
	 yellow:  "\e[33m"
	 cyan:	"\e[36m"
	 grey:	"\e[90m"
}

def history-path []: nothing -> path {
	$nu.cache-dir | path join "nu-dir-history.json"
}

def lock-path []: nothing -> path {
	$nu.cache-dir | path join "nu-dir-history.lock"
}

def read-history-file [file_path: path]: nothing -> record {
	try {
		let parsed = (open --raw $file_path | from json)
		let typ = ($parsed | describe)
		if not (($typ starts-with "list") or ($typ starts-with "table")) {
			return { ok: false, error: $"expected JSON array, got ($typ)" }
		}
		if ($parsed | length) > 0 {
			let cols = ($parsed | columns)
			if not (('path' in $cols) and ('count' in $cols) and ('last_visit' in $cols)) {
				return { ok: false, error: "missing required history columns" }
			}
		}
		{ ok: true, data: $parsed }
	} catch {|err|
		{ ok: false, error: $err.msg }
	}
}

def load-history [hist_path: path]: nothing -> any {
	let bak_path = $"($hist_path).bak"

	if not ($hist_path | path exists) {
		if ($bak_path | path exists) {
			let bak = (read-history-file $bak_path)
			if $bak.ok {
				print --stderr $"dir-history: restored missing history from ($bak_path)"
				let tmp_file = $"($hist_path).($nu.pid).tmp"
				try {
					^cp -f $bak_path $tmp_file
					^mv -f $tmp_file $hist_path
				}
				return $bak.data
			}
			error make { msg: $"dir-history: history missing and backup ($bak_path) is unreadable: ($bak.error)" }
		}
		return []
	}

	let primary = (read-history-file $hist_path)
	if $primary.ok {
		return $primary.data
	}

	let stamp = (date now | format date '%Y%m%d_%H%M%S_%6f')
	let suffix = (random chars --length 4)
	let corrupt_path = $"($hist_path).corrupt.($stamp).($nu.pid).($suffix)"
	^mv -f $hist_path $corrupt_path

	if ($bak_path | path exists) {
		let bak = (read-history-file $bak_path)
		if $bak.ok {
			print --stderr $"dir-history: corrupt history preserved at ($corrupt_path); recovered from ($bak_path)"
			let tmp_file = $"($hist_path).($nu.pid).tmp"
			^cp -f $bak_path $tmp_file
			^mv -f $tmp_file $hist_path
			return $bak.data
		}
	}

	error make {
		msg: $"dir-history: corrupt history preserved at ($corrupt_path) and no valid backup at ($bak_path); aborting write"
	}
}

def save-history [hist: list<record>, hist_path: path]: nothing -> nothing {
	let tmp_file = $"($hist_path).($nu.pid).tmp"
	$hist | to json | save --force --raw $tmp_file

	let check = (read-history-file $tmp_file)
	if not $check.ok {
		try { ^rm -f $tmp_file }
		error make { msg: $"dir-history: refused to save invalid JSON: ($check.error)" }
	}

	if ($hist_path | path exists) and (read-history-file $hist_path).ok {
		let bak_tmp = $"($hist_path).bak.($nu.pid).tmp"
		^cp -f $hist_path $bak_tmp
		^mv -f $bak_tmp $"($hist_path).bak"
	}

	^mv -f $tmp_file $hist_path
}

# Acquire an atomic mkdir lock so concurrent Nushell and Yazi writes never race.
def with-history-lock [action: closure]: nothing -> any {
	let lock_dir = (lock-path)
	mkdir ($lock_dir | path dirname)

	let deadline = ((date now) + $LOCK_TIMEOUT)
	mut acquired = false

	while (date now) < $deadline {
		if (^mkdir $lock_dir | complete | get exit_code) == 0 {
			$acquired = true
			break
		}

		let modified = try {
			ls --directory $lock_dir | get 0.modified
		} catch {
			null
		}
		if ($modified | is-not-empty) and ((date now) - $modified) > $LOCK_STALE_AGE {
			try { ^rm -rf $lock_dir }
			continue
		}

		sleep 10ms
	}

	if not $acquired {
		return null
	}

	try {
		let result = (do $action)
		try { ^rm -rf $lock_dir }
		$result
	} catch {|err|
		try { ^rm -rf $lock_dir }
		error make { msg: $err.msg }
	}
}

# Returns the ANSI escape prefix for a given visit count.
# Colours go grey → yellow → orange → red as the count grows.
def "count-color" [
	n: int
]: nothing -> string {
	match $n {
		$c if $c <= 1   => "\e[2;37m"       # dim grey  – visited once
		$c if $c <= 3   => "\e[38;5;245m"   # grey
		$c if $c <= 5   => "\e[38;5;250m"   # bright grey
		$c if $c <= 9   => "\e[38;5;220m"   # yellow
		$c if $c <= 19  => "\e[38;5;214m"   # light orange
		$c if $c <= 49  => "\e[38;5;208m"   # orange
		$c if $c <= 99  => "\e[38;5;202m"   # deep orange
		$c if $c <= 199 => "\e[38;5;196m"   # red
		_               => "\e[1;38;5;196m" # bold red — the fan favourites
	}
}

def canonical-home []: nothing -> string {
	$nu.home-dir | path expand | str trim --right --char '/'
}

# Replace the canonical home directory prefix with `~`.
def contract-home-path [home: string]: string -> string {
	let target = $in
	if ($home | is-empty) {
		$target
	} else if $target == $home {
		"~"
	} else if ($target | str starts-with $"($home)/") {
		$"~/($target | path relative-to $home)"
	} else {
		$target
	}
}

# Dereference symlinks, optionally drop missing/non-directory paths, normalize
# home paths to `~`/`~/...`, and merge duplicate canonical targets by summing
# `count` and keeping the latest `last_visit`.
def normalize-history [
	--prune-missing # Drop entries whose directories do not currently exist on disk.
]: any -> list<record> {
	let items = $in
	if ($items | is-empty) {
		return []
	}

	let home = (canonical-home)

	$items
	| each {|row|
		let resolved = ($row.path | path expand)
		if ($resolved | path exists) and ($resolved | path type) == 'dir' {
			$row | update path ($resolved | contract-home-path $home)
		} else if $prune_missing {
			null
		} else {
			$row
		}
	}
	| compact
	| group-by path
	| values
	| each {|group|
		if ($group | length) == 1 {
			$group.0
		} else {
			let latest = (
				$group
				| insert _ts { $in.last_visit | into datetime }
				| sort-by _ts --reverse
				| get 0.last_visit
			)
			{
				path: $group.0.path
				count: ($group | get count | math sum)
				last_visit: $latest
			}
		}
	}
}

# Sort directory history entries by frecency: count / (age_in_days + 1.0).
export def "sort-by-frecency" []: any -> any {
	let items = $in
	if ($items | is-empty) {
		return []
	}

	let now = (date now)

	$items
	| insert frecency {|row|
		let raw_age = (($now - ($row.last_visit | into datetime)) / 1day)
		let age_days = if $raw_age < 0 { 0.0 } else { $raw_age }
		$row.count / ($age_days + 1.0)
	}
	| sort-by frecency --reverse
	| reject frecency
}

# Record a directory visit with locking, 5s deduplication, and tiered eviction.
export def "record" [
	dir: string # Directory path to record.
]: nothing -> nothing {
	if ($dir | is-empty) {
		return
	}

	let expanded = ($dir | path expand)
	if not ($expanded | path exists) or ($expanded | path type) != 'dir' {
		return
	}

	let stored_path = ($expanded | contract-home-path (canonical-home))
	let hist_path = (history-path)

	try {
		with-history-lock {
			mut hist = (load-history $hist_path)
			let now = (date now)

			let existing = ($hist | where path == $stored_path | get --optional 0)
			if ($existing | is-not-empty) {
				let elapsed = ($now - ($existing.last_visit | into datetime))
				if $elapsed >= 0sec and $elapsed < $DIR_HISTORY_DEDUP_WINDOW {
					return
				}

				$hist = ($hist | each {|row|
					if $row.path == $stored_path {
						$row
						| update count ($row.count + 1)
						| update last_visit $now
					} else {
						$row
					}
				})
			} else {
				$hist = ($hist | append {
					path: $stored_path
					count: 1
					last_visit: $now
				})
			}

			# Enforce the maximum size via a tiered eviction pipeline:
			#   1. Drop missing/non-dir paths, dereference symlinks, and merge duplicates.
			#   2. Drop stale single-visit entries (count == 1 and older than 30 days).
			#   3. Trim remaining entries by frecency score, keeping the top DIR_HISTORY_MAX.
			if ($hist | length) > $DIR_HISTORY_MAX {
				$hist = ($hist | normalize-history --prune-missing)

				if ($hist | length) > $DIR_HISTORY_MAX {
					let cutoff = ($now - $DIR_HISTORY_STALE_AGE)
					$hist = ($hist | where {|row|
						not ($row.count == 1 and ($row.last_visit | into datetime) < $cutoff)
					})
				}

				if ($hist | length) > $DIR_HISTORY_MAX {
					$hist = ($hist | sort-by-frecency | first $DIR_HISTORY_MAX)
				}
			}

			save-history $hist $hist_path
		} | ignore
	} catch {|err|
		print --stderr $err.msg
	}
}

# Resolve symlinks, drop missing/non-dir entries, and merge duplicate paths.
export def "clean" []: nothing -> record {
	let hist_path = (history-path)
	with-history-lock {
		let current = (load-history $hist_path)
		let normalized = ($current | normalize-history --prune-missing)
		let changed = ($normalized != $current)
		if $changed {
			save-history $normalized $hist_path
		}
		{
			before: ($current | length)
			after: ($normalized | length)
			changed: $changed
		}
	} | default { before: 0, after: 0, changed: false }
}

export def "pick" [
	--by-frequency  # Sort by visit count instead of recency.
	--by-frecency   # Sort by frecency score (frequency + recency).
	--max: int # Override the history limit for this invocation.
]: nothing -> string {

	let hist_path = (history-path)
	let max = ($max | default $DIR_HISTORY_MAX)

	# Lazy cleanup: dereference symlinks and merge duplicates without pruning
	# missing/unmounted paths from disk.
	mut hist = (with-history-lock {
		let current = (load-history $hist_path)
		let normalized = ($current | normalize-history)
		if $normalized != $current {
			save-history $normalized $hist_path
		}
		$normalized
	} | default [])

	# Hide missing/unmounted directories from fzf display only.
	$hist = ($hist | where {
		let resolved = ($in.path | path expand)
		($resolved | path exists) and ($resolved | path type) == 'dir'
	})

	if ($hist | is-empty) {
		return ""
	}

	# Sort: by default newest first; with --by-frecency, frecency score; with --by-frequency, most-visited first.
	$hist = if $by_frecency {
		$hist | sort-by-frecency
	} else if $by_frequency {
		$hist | sort-by count --reverse
	} else {
		$hist | sort-by last_visit --reverse
	}

	# Limit the number of candidates sent to fzf.
	$hist = ($hist | first $max)

	# ---- Build coloured display lines --------------------------------
	# Field 1 (shown):  [N]  ~/path/to/dir   2026-11-12 10:30
	# Field 2 (hidden): expanded absolute path for preview & return
	let lines = ($hist | each {|row|
		let count_col = (count-color $row.count)
		let date_str  = ($row.last_visit | format date '%Y-%m-%d %H:%M')
		let full_path = ($row.path | path expand)
		let display   = [
			$"($count_col)[($row.count)]($A.reset)"
			$"($A.cyan)($row.path)($A.reset)"
			$"($A.dim)($date_str)($A.reset)"
		] | str join "  "
		$"($display)\t($full_path)"
	} | str join (char newline))

	# ---- Pick the best preview command available ---------------------
	# eza is the prettiest; lsd is close; GNU ls with --color=always is
	# the safe fallback (^ls forces the external binary, bypassing
	# Nushell's table-formatted `ls`).
	let preview_cmd = if (which eza | is-not-empty) {
		"eza --tree --level=2 --icons --group-directories-first --color=always {2}"
	} else if (which lsd | is-not-empty) {
		"lsd --tree --depth=2 --color=always {2}"
	} else {
		"^ls -la --color=always {2}"
	}

	 # ---- Run fzf -----------------------------------------------------
	let selected = (
		$lines
		| fzf --ansi
			  --ignore-case
			  --scheme=path
			  --delimiter "\t"
			  --with-nth 1
			  --prompt "  CD  ➜  "
			  --pointer "  "
			  --marker "  "
			  --border rounded
			  --border-label " Recent Directories "
			  --border-label-pos 2
			  --preview $preview_cmd
			  --preview-window "right:55%:wrap"
			  --preview-label " Preview "
			  --color "fg:white,bg:-1,hl:magenta,fg+:bright-white,bg+:-1,hl+:bright-magenta,prompt:yellow,pointer:bright-yellow,marker:green,spinner:cyan,info:cyan,header:grey,border:bright-black,label:cyan"
			  --height 80%
			  --layout reverse
			  --info inline-right
			  --separator "─"
		| str trim
	)

	if ($selected | is-empty) {
		return ""
	}

	echo $selected

	# Field 2 (index 1 after tab split) is the expanded absolute path.
	$selected
	| split row "\t"
	| get --optional 1
}

export def --env main [
	--by-frequency
	--by-frecency
	--max: int
] {
	let target = (pick --by-frequency=$by_frequency --by-frecency=$by_frecency --max=$max)
	if ($target | is-not-empty) {
		cd $target
	}
}
