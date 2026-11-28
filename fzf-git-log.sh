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
  local DELTA_OPTIONS="--paging=never --dark --syntax-theme=none --side-by-side --line-numbers --tabs=4 --hyperlinks --commit-style=omit --file-style=omit --hunk-header-style=omit --keep-plus-minus-markers"
  local DELTA_SYNTAX="\
		--line-numbers-left-format='{nm:^4}│' \
		--line-numbers-right-format='{np:^4}│' \
		--line-numbers-zero-style='#6c7086' \
		--line-numbers-left-style='#6c7086' \
		--line-numbers-right-style='#6c7086' \
		--line-numbers-minus-style='#f38ba8' \
		--line-numbers-plus-style='#a6e3a1' \
		--minus-style='#f38ba8' \
		--plus-style='#a6e3a1' \
		--minus-emph-style='#f38ba8' \
		--plus-emph-style='#a6e3a1' \
		"

  # diff block starts (same detection as telescope.lua diff_block_starts)
  local DIFF_STARTS_AWK
  read -r -d '' DIFF_STARTS_AWK <<'AWK'
{
	gsub(/\033\[[0-9;]*m/, "")
	gsub(/\033\]8;[^\033]*\033\\/, "")
	changed = prev
	if (match($0, /^ *[0-9]* *│/)) {
		num = substr($0, 1, RLENGTH)
		gsub(/[^0-9]/, "", num)
		marker = substr($0, RSTART + RLENGTH, 1)
		if (marker == "-") changed = 1
		else if (num != "") changed = 0
		else if ($0 ~ /^ +│ +[0-9]+ *│\+/) changed = 1
	}
	if (changed && !prev) print NR
	prev = changed
}
AWK

  # jump to next/prev diff block: $1=state dir, $2=next|prev
  local DIFF_JUMP_SH
  read -r -d '' DIFF_JUMP_SH <<'SH'
top=$(cat "$1/top")
if [ "$2" = next ]; then
	target=$(awk -v t="$top" '$1 > t { print; exit }' "$1/starts")
else
	target=$(awk -v t="$top" '$1 < t { x = $1 } END { if (x != "") print x }' "$1/starts")
fi
[ -z "$target" ] && exit 0
echo "$target" >"$1/top"
printf 'preview-top'
i=1
while [ "$i" -lt "$target" ]; do
	printf '+preview-down'
	i=$((i + 1))
done
SH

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
          --bind='tab:toggle-preview' \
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

    # diff jump state
    local state_dir
    state_dir=$(mktemp -d "${TMPDIR:-/tmp}/fzf-git-log-state.XXXXXX") || continue
    printf '%s\n' "$DIFF_STARTS_AWK" >"$state_dir/starts.awk"
    printf '%s\n' "$DIFF_JUMP_SH" >"$state_dir/jump.sh"

    while true; do
      # select commit file
      commit_file=$(
        git -c core.quotePath=false diff-tree --no-commit-id --name-only -r "$commit_hash" |
          fzf --bind 'scroll-up:preview-up,scroll-down:preview-down' \
            --bind="f10:transform:sh '$state_dir/jump.sh' '$state_dir' next" \
            --bind="f9:transform:sh '$state_dir/jump.sh' '$state_dir' prev" \
            --preview-window=right:80% \
            --preview="bom=\$(printf '\357\273\277'); git show -U65535 --format= --no-ext-diff $commit_hash -- {} | sed \"s/^\([-+]\)\${bom}/\1/\" | delta $DELTA_OPTIONS $DELTA_SYNTAX --width=\$FZF_PREVIEW_COLUMNS | tee '$state_dir/out'; awk -f '$state_dir/starts.awk' '$state_dir/out' >'$state_dir/starts'; echo 1 >'$state_dir/top'"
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

    # cleanup diff jump state
    rm -f "$state_dir/starts.awk" "$state_dir/jump.sh" "$state_dir/out" "$state_dir/starts" "$state_dir/top"
    rmdir "$state_dir"
  done
}
