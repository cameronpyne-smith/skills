#!/usr/bin/env bash
set -euo pipefail

label="salmons"
exclude="on hold"
columns="Priority,Todo,No Status"
repo="remundo-xml/Remundo.Ui.Platform"
project=3

while [ $# -gt 0 ]; do
  case "$1" in
    --label) label="$2"; shift 2 ;;
    --exclude) exclude="$2"; shift 2 ;;
    --columns) columns="$2"; shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
done

q="repo:$repo is:issue is:open no:assignee label:\"$label\""
IFS=',' read -ra ex <<< "$exclude"
for e in "${ex[@]}"; do
  [ -n "$e" ] && q="$q -label:\"$e\""
done

cols_json="[\"$(echo "$columns" | sed 's/,/","/g')\"]"

gh api graphql --paginate -f q="$q" -f query='
query($q:String!,$endCursor:String){
  search(query:$q,type:ISSUE,first:100,after:$endCursor){
    pageInfo{hasNextPage endCursor}
    nodes{...on Issue{
      number title createdAt
      subIssuesSummary{total completed}
      closedByPullRequestsReferences(first:10,includeClosedPrs:true){nodes{state}}
      timelineItems(first:50,itemTypes:[CROSS_REFERENCED_EVENT]){nodes{...on CrossReferencedEvent{source{...on PullRequest{state}}}}}
      projectItems(first:10){nodes{project{number} status:fieldValueByName(name:"Status"){...on ProjectV2ItemFieldSingleSelectValue{name}}}}
    }}
  }
}' --jq "
  .data.search.nodes[]
  | ([.projectItems.nodes[].project.number]) as \$ps
  | ([.projectItems.nodes[]|select(.project.number==$project)|.status.name][0]) as \$st
  | (if (\$ps|index($project)) then (\$st // \"No Status\") elif (\$ps|length)==0 then \"No Status\" else \"intake\" end) as \$col
  | select(\$col as \$c | $cols_json | index(\$c))
  | select((.subIssuesSummary.total - .subIssuesSummary.completed) == 0)
  | select([.closedByPullRequestsReferences.nodes[], .timelineItems.nodes[].source|select(.state==\"OPEN\" or .state==\"MERGED\")]|length==0)
  | [\$col, .number, .createdAt[0:10], (if (\$ps|index($project)) then \"on-board\" else \"off-board\" end), .title]
  | @tsv
"
