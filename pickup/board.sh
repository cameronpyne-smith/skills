#!/usr/bin/env bash
set -euo pipefail

owner="remundo-xml"
repo="remundo-xml/Remundo.Ui.Platform"
project=3

usage() {
  echo "usage: board.sh claim <issue>" >&2
  echo "       board.sh revert <issue> <prev-column> <added:true|false> <item-id>" >&2
  exit 2
}

project_id() {
  gh project view "$project" --owner "$owner" --format json --jq .id
}

status_field() {
  gh project field-list "$project" --owner "$owner" --format json --jq '.fields[] | select(.name=="Status") | .id'
}

option_id() {
  gh project field-list "$project" --owner "$owner" --format json --jq ".fields[] | select(.name==\"Status\") | .options[] | select(.name==\"$1\") | .id"
}

item_of() {
  gh api graphql -f query="query{repository(owner:\"${repo%/*}\",name:\"${repo#*/}\"){issue(number:$1){projectItems(first:10){nodes{id project{number} status:fieldValueByName(name:\"Status\"){...on ProjectV2ItemFieldSingleSelectValue{name}}}}}}}" \
    --jq ".data.repository.issue.projectItems.nodes[] | select(.project.number==$project) | [.id, (.status.name // \"No Status\")] | @tsv"
}

[ $# -ge 2 ] || usage
cmd="$1"; issue="$2"

case "$cmd" in
  claim)
    found="$(item_of "$issue")"
    if [ -n "$found" ]; then
      item="$(cut -f1 <<< "$found")"; prev="$(cut -f2 <<< "$found")"; added=false
    else
      item="$(gh project item-add "$project" --owner "$owner" --url "https://github.com/$repo/issues/$issue" --format json --jq .id)"
      prev="No Status"; added=true
    fi
    gh issue edit "$issue" -R "$repo" --add-assignee @me >/dev/null
    gh project item-edit --id "$item" --project-id "$(project_id)" --field-id "$(status_field)" --single-select-option-id "$(option_id "In Progress")" >/dev/null
    printf 'prev=%s\tadded=%s\titem=%s\n' "$prev" "$added" "$item"
    ;;
  revert)
    [ $# -eq 5 ] || usage
    prev="$3"; added="$4"; item="$5"
    gh issue edit "$issue" -R "$repo" --remove-assignee @me >/dev/null
    if [ "$added" = true ]; then
      gh project item-delete "$project" --owner "$owner" --id "$item" >/dev/null
    elif [ "$prev" = "No Status" ]; then
      gh project item-edit --id "$item" --project-id "$(project_id)" --field-id "$(status_field)" --clear >/dev/null
    else
      gh project item-edit --id "$item" --project-id "$(project_id)" --field-id "$(status_field)" --single-select-option-id "$(option_id "$prev")" >/dev/null
    fi
    echo "reverted #$issue to $prev"
    ;;
  *) usage ;;
esac
