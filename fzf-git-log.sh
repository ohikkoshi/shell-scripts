#!/bin/bash
# shellcheck disable=SC2016,SC2155
#
# @delta https://github.com/dandavison/delta
# @fzf https://github.com/junegunn/fzf
#
# requires fzf 0.74.0+ (result-final)
# merge commits are not selectable (diff-tree shows no files for them)
function fzf_git_log() {
	# commit graph (lanes stay fixed per branch, colored by lane)
	local GRAPH_AWK
	read -r -d '' GRAPH_AWK <<'AWK'
function color(j) { return "\033[" pal[(j - 1) % 5 + 1] "m" }
function cell(j, t) { return t == 0 ? " " : color(j) G[t] "\033[0m" }
# box chars are compared as numbers: BSD awk treats them as equal under UTF-8 locales
# 0:" " 1:│ 2:─ 3:┼ 4:● 5:╯ 6:╰ 7:╮ 8:╭ 9:┤ 10:├ 11:┴ 12:┬ 13:○(merge)
function hline(a, b, k,    j, t) {
	for (j = a; j < b; j++) {
		if (j > a) {
			t = c[j]
			if (t == 0) c[j] = 2
			else if (t == 1 || t == 9 || t == 10) c[j] = 3
			else if (t == 5 || t == 6) c[j] = 11
			else if (t == 7 || t == 8) c[j] = 12
			if (t == 0) cc[j] = k
		}
		g[j] = 2; gc[j] = k
	}
}
function render(w,    j, s) {
	s = ""
	for (j = 1; j <= w; j++) {
		s = s cell(cc[j], c[j])
		if (j < w) s = s cell(gc[j], g[j])
	}
	return s
}
function reset_cells(w,    j) {
	for (j = 1; j <= w; j++) { c[j] = lanes[j] != "" ? 1 : 0; g[j] = 0; gc[j] = j; cc[j] = j }
}
BEGIN {
	split("34 33 35 32 31", pal, " ")
	split("│ ─ ┼ ● ╯ ╰ ╮ ╭ ┤ ├ ┴ ┬ ○", G, " ")
	n = 0
}
{
	h = $1
	np = split($2, P, " ")

	# lane of this commit
	me = 0
	for (j = 1; j <= n; j++) if (lanes[j] == h) { me = j; break }
	if (!me) {
		for (j = 1; j <= n; j++) if (lanes[j] == "") { me = j; break }
		if (!me) me = ++n
	}

	# lanes merging into this commit end here (not reused on this row)
	nm = 0
	for (j = 1; j <= n; j++) {
		if (j == me || lanes[j] != h) continue
		lanes[j] = ""
		freed[j] = NR
		M[++nm] = j
	}

	# first parent keeps the lane, other parents get (or join) a lane
	lanes[me] = np ? P[1] : ""
	nk = 0
	for (i = 2; i <= np; i++) {
		k = 0
		for (j = 1; j <= n; j++) if (j != me && lanes[j] == P[i]) { k = j; break }
		if (k) isnew[k] = 0
		else {
			for (j = 1; j <= n; j++) if (j != me && lanes[j] == "" && freed[j] != NR) { k = j; break }
			if (!k) k = ++n
			lanes[k] = P[i]; isnew[k] = 1
		}
		K[++nk] = k
	}

	# line 1: commit + merging lanes + connectors to other parents
	reset_cells(n)
	c[me] = np > 1 ? 13 : 4
	for (i = 1; i <= nm; i++) { k = M[i]; c[k] = k > me ? 5 : 6 }
	for (i = 1; i <= nk; i++) {
		k = K[i]
		if (k > me) c[k] = isnew[k] ? 7 : 9
		else c[k] = isnew[k] ? 8 : 10
	}
	for (i = 1; i <= nm; i++) { k = M[i]; if (k > me) hline(me, k, k); else hline(k, me, k) }
	for (i = 1; i <= nk; i++) { k = K[i]; if (k > me) hline(me, k, k); else hline(k, me, k) }
	line1 = render(n)

	# line 2: vertical lanes only
	reset_cells(n)
	line2 = render(n)

	while (n > 0 && lanes[n] == "") n--

	printf "%s\t%s %s\n", h, line1, $3
	printf "\t%s %s\n", line2, $4
}
AWK

	# git-delta
	local DELTA_OPTIONS="--dark --syntax-theme=none --side-by-side --line-numbers --tabs=4 --hyperlinks --commit-style=omit --hunk-header-style=omit"
	local DELTA_SYNTAX="\
		--line-numbers-left-format={nm:^4} \
		--line-numbers-right-format={np:^4} \
		--line-numbers-zero-style='#6c7086' \
		--line-numbers-minus-style='#F38BA8' \
		--line-numbers-plus-style='#A6E3A1' \
		--minus-style='#F38BA8' \
		--plus-style='#A6E3A1' \
		--minus-emph-style='#F38BA8' \
		--plus-emph-style='#A6E3A1' \
		"

	# editor
	local EDITOR_CMD=(nvim -d)

	# fzf
	local fzf_output
	local commit_hash
	local commit_file
	local commit_pos=1 commit_query="" fzf_query fzf_pos fzf_sel

	while true; do
		# select commit hash
		fzf_output=$(
			git log --all --topo-order --parents --color=always --date=format:'%y/%m/%d %H:%M' \
				--format='%H%x1f%P%x1f%C(yellow ul)%h%C(reset) %C(white ul dim)%ad%C(reset) %C(white ul dim)%cn%C(auto)%d%C(reset)%x1f%C(white)%s%C(reset)' "$@" |
				awk -F$'\x1f' "$GRAPH_AWK" |
				fzf --bind='enter:transform:[ -n {1} ] && [ -n "$(git -c core.quotePath=false diff-tree --no-commit-id --name-only -r {1} | head -1)" ] && echo "print($FZF_POS)+accept" || echo ignore' \
					--bind="result-final:pos($commit_pos)+unbind(result-final)" \
					--query="$commit_query" --print-query \
					--ansi --no-sort --reverse --tiebreak=index \
					--delimiter=$'\t' --with-nth=2.. \
					--preview-window=right:50% \
					--preview '[ -n {1} ] && git show --name-status --color=always {1}'
		) || return

		# <ESC>: quit
		{
			read -r fzf_query
			read -r fzf_pos
			read -r fzf_sel
		} <<<"$fzf_output"
		commit_query=$fzf_query
		commit_pos=$fzf_pos
		commit_hash=$(cut -f1 <<<"$fzf_sel")
		[[ -z "$commit_hash" ]] && continue

		while true; do
			# select commit file
			commit_file=$(
				git -c core.quotePath=false diff-tree --no-commit-id --name-only -r "$commit_hash" |
					fzf --bind 'scroll-up:preview-up,scroll-down:preview-down' \
						--preview-window=right:80% \
						--preview="git show -U65535 --no-prefix --color=always $commit_hash -- {} | delta $DELTA_OPTIONS $DELTA_SYNTAX --width=\$FZF_PREVIEW_COLUMNS"
			) || break

			# <ESC> back
			[[ -z "$commit_file" ]] && continue

			# create temporary files
			local file_ext="${commit_file##*/}" && file_ext="${file_ext##*.}"
			[[ -z "$file_ext" || "$file_ext" == "${commit_file##*/}" ]] && file_ext="txt"

			local temp_dir
			temp_dir=$(mktemp -d "${TMPDIR:-/tmp}/fzf-git-log.XXXXXX") || continue
			local temp_before="$temp_dir/before.${file_ext}"
			local temp_after="$temp_dir/after.${file_ext}"

			# get file content before and after the commit
			git show "$commit_hash~1:$commit_file" >"$temp_before" 2>/dev/null || : >"$temp_before"
			git show "$commit_hash:$commit_file" >"$temp_after" 2>/dev/null || : >"$temp_after"

			# open editor
			"${EDITOR_CMD[@]}" "$temp_before" "$temp_after"

			# cleanup temporary files
			rm -f "$temp_before" "$temp_after"
			rmdir "$temp_dir"
		done
	done
}
