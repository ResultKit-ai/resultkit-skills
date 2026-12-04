#!/usr/bin/env bash
# Copy the skills get_skills_to_copy returned into this computer's skills folder.
# Usage: copy-skills.sh <answer.json|-> [skills-folder]   (default folder: ~/.claude/skills, or $RKIT_SKILLS_DIR)
# Writes a skill only when its saved_at differs from the last copy, and removes only skills this script copied earlier
# that are no longer in the answer (unshared or deleted). Anything else in the folder is never touched.
set -euo pipefail
src="${1:?usage: copy-skills.sh <answer.json|-> [skills-folder]}"
dest="${2:-${RKIT_SKILLS_DIR:-$HOME/.claude/skills}}"
state="$dest/.resultkit-copied.json"
answer=$(cat "$([ "$src" = - ] && echo /dev/stdin || echo "$src")")
# Refuse anything that is not a real answer: an empty or error reply must not read as "no skills" and wipe the copies.
jq -e '.skills | type == "array"' <<<"$answer" >/dev/null || { echo "copy-skills: not a get_skills_to_copy answer" >&2; exit 2; }
mkdir -p "$dest"
[ -f "$state" ] || echo '{}' >"$state"
copied=0 same=0 removed=0 bad=0 keep='{}'
slug() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-+|-+$//g'; }
while IFS= read -r skill; do
  name=$(jq -r .name <<<"$skill"); at=$(jq -r .saved_at <<<"$skill"); s=$(slug "$name")
  # A path that escapes the skill's folder is refused; the skill is skipped and the run exits 1.
  if [ -z "$s" ] || jq -e '[.files[]?.path | select(startswith("/") or test("(^|/)\\.\\.(/|$)") or . == "")] | length > 0' <<<"$skill" >/dev/null; then
    echo "copy-skills: skipped '$name': unsafe name or file path" >&2; bad=1
    # keep the last good copy: a skipped skill stays in the state, so the removal below leaves it alone
    keep=$(jq -c --arg s "$s" --slurpfile o "$state" 'if $o[0][$s] then .[$s] = $o[0][$s] else . end' <<<"$keep"); continue
  fi
  keep=$(jq -c --arg s "$s" --arg at "$at" '.[$s] = $at' <<<"$keep")
  if [ -d "$dest/$s" ] && [ "$(jq -r --arg s "$s" '.[$s] // ""' "$state")" = "$at" ]; then same=$((same + 1)); continue; fi
  tmp="$dest/.$s.new"; rm -rf "$tmp"; mkdir -p "$tmp"
  jq -r .skill_md <<<"$skill" >"$tmp/SKILL.md"
  # Claude loads a skill only with a name and description up top; add them when the text has none.
  if ! head -1 "$tmp/SKILL.md" | grep -qx -- '---'; then
    { printf -- '---\nname: %s\ndescription: %s\n---\n' "$s" "$(jq -c .description <<<"$skill")"; cat "$tmp/SKILL.md"; } >"$tmp/SKILL.md.x"
    mv "$tmp/SKILL.md.x" "$tmp/SKILL.md"
  fi
  while IFS= read -r f; do
    p=$(jq -r .path <<<"$f"); mkdir -p "$tmp/$(dirname "$p")"; jq -j .content <<<"$f" >"$tmp/$p"
  done < <(jq -c '.files[]?' <<<"$skill")
  rm -rf "$dest/$s"; mv "$tmp" "$dest/$s"; copied=$((copied + 1))
done < <(jq -c '.skills[]' <<<"$answer")
for old in $(jq -r --argjson k "$keep" 'keys[] | select($k[.] | not)' "$state"); do
  rm -rf "${dest:?}/$old"; removed=$((removed + 1))
done
echo "$keep" >"$state.tmp" && mv "$state.tmp" "$state"
echo "copied $copied, unchanged $same, removed $removed"
exit "$bad"
