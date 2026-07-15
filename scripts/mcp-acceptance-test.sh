#!/usr/bin/env bash
set -euo pipefail

# Acceptance test for the hosted Pomohabits MCP integration surface.
#
# Exercises the deployed MCP function end to end: auth rejection, initialize,
# tools/list, and a full list -> add -> list -> complete -> list cycle against
# the three habit tools (list_habits, add_habit, complete_habit). Also proves
# the hard cutover from the old task-named tools by asserting that
# list_tasks/add_task/complete_task are rejected as unknown tools.
#
# Requires: bash, curl, jq.
#
# Env vars:
#   MCP_URL               MCP endpoint (default: hosted prod endpoint below)
#   MCP_JWT               required; a valid Supabase user JWT
#   MCP_PROTOCOL_VERSION  MCP-Protocol-Version header (default: 2025-06-18)
#   MCP_CLEANUP           set to 1 to delete the habit this run creates
#   SUPABASE_URL          required when MCP_CLEANUP=1
#   SUPABASE_ANON_KEY     required when MCP_CLEANUP=1
#
# Example:
#   MCP_JWT="$JWT" MCP_CLEANUP=1 \
#     SUPABASE_URL="https://qshmlcurqpvhagffrhzr.supabase.co" \
#     SUPABASE_ANON_KEY="$ANON_KEY" \
#     bash scripts/mcp-acceptance-test.sh

if ! command -v jq >/dev/null 2>&1; then
  echo "jq is required to run this script. Install it and retry." >&2
  exit 1
fi

MCP_URL="${MCP_URL:-https://qshmlcurqpvhagffrhzr.supabase.co/functions/v1/mcp}"
MCP_JWT="${MCP_JWT:?Set MCP_JWT to a Supabase user JWT before running this script.}"
MCP_PROTOCOL_VERSION="${MCP_PROTOCOL_VERSION:-2025-06-18}"
MCP_CLEANUP="${MCP_CLEANUP:-0}"
SUPABASE_URL="${SUPABASE_URL:-}"
SUPABASE_ANON_KEY="${SUPABASE_ANON_KEY:-}"

WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

# --- printers ---------------------------------------------------------------

pass() {
  local step="$1" msg="$2"
  echo "[$step] PASS $msg"
}

fail() {
  local step="$1" expected="$2" got="$3"
  echo "[$step] FAIL" >&2
  echo "  expected: $expected" >&2
  echo "  got:      $got" >&2
  exit 1
}

# --- JSON-RPC id counter -----------------------------------------------------
#
# Must be called as a bare statement (never inside "$(...)"): command
# substitution forks a subshell, and a subshell's mutation of RPC_ID would
# not survive back into this shell. Call `next_id` on its own line, then read
# the freshly incremented $RPC_ID.

RPC_ID=0
next_id() {
  RPC_ID=$((RPC_ID + 1))
}

# --- jq helper (never fails the script under set -e) ------------------------

jq_get() {
  local json="$1" filter="$2"
  shift 2
  printf '%s' "$json" | jq -r "$@" "$filter" 2>/dev/null || true
}

# --- request builders --------------------------------------------------------

build_init_req() {
  local id="$1"
  jq -n --argjson id "$id" --arg pv "$MCP_PROTOCOL_VERSION" '{
    jsonrpc: "2.0",
    id: $id,
    method: "initialize",
    params: {
      protocolVersion: $pv,
      capabilities: {},
      clientInfo: {name: "mcp-acceptance-test", version: "1.0.0"}
    }
  }'
}

build_call_req() {
  local id="$1" tool="$2" args_json="$3"
  jq -n --argjson id "$id" --arg tool "$tool" --argjson args "$args_json" \
    '{jsonrpc: "2.0", id: $id, method: "tools/call", params: {name: $tool, arguments: $args}}'
}

# --- transport helpers --------------------------------------------------------

# mcp_post <json-body> -> raw HTTP response body on stdout (always HTTP 200 SSE
# for authenticated MCP requests per the deployed function's contract).
mcp_post() {
  local body="$1"
  curl -sS -N --max-time 30 \
    -H "Content-Type: application/json" \
    -H "Accept: application/json, text/event-stream" \
    -H "Authorization: Bearer $MCP_JWT" \
    -H "MCP-Protocol-Version: $MCP_PROTOCOL_VERSION" \
    -d "$body" \
    "$MCP_URL"
}

# raw_post <auth-header-or-empty> <json-body> <out-file> -> prints HTTP status
# code; writes the response body to <out-file>. Used only for the auth-gate
# probes, where the HTTP status itself is the assertion.
raw_post() {
  local auth="$1" body="$2" outfile="$3"
  local args=(-sS -N --max-time 30 -o "$outfile" -w '%{http_code}'
    -H "Content-Type: application/json"
    -H "Accept: application/json, text/event-stream"
    -H "MCP-Protocol-Version: $MCP_PROTOCOL_VERSION")
  if [[ -n "$auth" ]]; then
    args+=(-H "Authorization: $auth")
  fi
  curl "${args[@]}" -d "$body" "$MCP_URL"
}

# sse_json <response-body> -> the JSON payload from the first "data: " line.
# All MCP responses come back as SSE (event: message / data: {json}); this
# extracts the JSON-RPC envelope the assertions actually check.
sse_json() {
  local resp="$1" line
  line="$(printf '%s\n' "$resp" | grep -m1 '^data: ' || true)"
  printf '%s' "${line#data: }"
}

# =============================================================================
# 1. Unauthenticated request is rejected with HTTP 401.
# =============================================================================

next_id
probe_req="$(build_init_req "$RPC_ID")"
step1_body="$WORKDIR/step1-body"
http_code="$(raw_post "" "$probe_req" "$step1_body")"
resp_body="$(cat "$step1_body")"
if [[ "$http_code" == "401" ]] && printf '%s' "$resp_body" | grep -qi "unauthorized"; then
  pass 1 "unauthenticated POST rejected with HTTP 401 and an \"unauthorized\" body"
else
  fail 1 "HTTP 401 with body containing \"unauthorized\"" "HTTP $http_code, body: $resp_body"
fi

# 1b. An invalid bearer token is rejected the same way.

next_id
probe_req="$(build_init_req "$RPC_ID")"
step1b_body="$WORKDIR/step1b-body"
http_code="$(raw_post "Bearer not-a-valid-jwt" "$probe_req" "$step1b_body")"
resp_body="$(cat "$step1b_body")"
if [[ "$http_code" == "401" ]]; then
  pass 1b "invalid bearer token rejected with HTTP 401"
else
  fail 1b "HTTP 401" "HTTP $http_code, body: $resp_body"
fi

# =============================================================================
# 2. initialize
# =============================================================================

next_id
req="$(build_init_req "$RPC_ID")"
resp="$(mcp_post "$req")"
result="$(sse_json "$resp")"
[[ -n "$result" ]] || fail 2 "an SSE data: line with a JSON-RPC response" "raw response: $resp"
server_name="$(jq_get "$result" '.result.serverInfo.name // empty')"
protocol_version="$(jq_get "$result" '.result.protocolVersion // empty')"
if [[ "$server_name" == "pomohabits-mcp" && -n "$protocol_version" ]]; then
  pass 2 "initialize returned serverInfo.name=pomohabits-mcp, protocolVersion=$protocol_version"
else
  fail 2 "result.serverInfo.name == \"pomohabits-mcp\" and a non-empty result.protocolVersion" "$result"
fi

# =============================================================================
# 3. tools/list exposes exactly the 3 habit tools.
# =============================================================================

next_id
req="$(jq -n --argjson id "$RPC_ID" '{jsonrpc: "2.0", id: $id, method: "tools/list", params: {}}')"
resp="$(mcp_post "$req")"
result="$(sse_json "$resp")"
[[ -n "$result" ]] || fail 3 "an SSE data: line with a JSON-RPC response" "raw response: $resp"
tool_names="$(jq_get "$result" '[.result.tools[].name] | sort | join(",")')"
if [[ "$tool_names" == "add_habit,complete_habit,list_habits" ]]; then
  pass 3 "tools/list returned exactly add_habit, complete_habit, list_habits"
else
  fail 3 "add_habit,complete_habit,list_habits" "$tool_names"
fi

# =============================================================================
# 4. Baseline list_habits: the unique test habit name does not exist yet.
# =============================================================================

TEST_NAME="S-10 acceptance $(date -u +%Y%m%dT%H%M%SZ)-$$"

next_id
req="$(build_call_req "$RPC_ID" "list_habits" '{"timezone":"UTC"}')"
resp="$(mcp_post "$req")"
result="$(sse_json "$resp")"
[[ -n "$result" ]] || fail 4 "an SSE data: line with a JSON-RPC response" "raw response: $resp"
content_text="$(jq_get "$result" '.result.content[0].text // empty')"
[[ -n "$content_text" ]] || fail 4 "result.content[0].text present" "$result"
is_array="$(jq_get "$content_text" 'if (type == "array") then "true" else "false" end')"
already_present="$(jq_get "$content_text" 'any(.[]; .name == $n)' --arg n "$TEST_NAME")"
if [[ "$is_array" == "true" && "$already_present" == "false" ]]; then
  pass 4 "baseline list_habits is an array and does not contain the test habit yet"
else
  fail 4 "an array not containing name=\"$TEST_NAME\"" "$content_text"
fi

# =============================================================================
# 5. add_habit creates the test habit.
# =============================================================================

add_args="$(jq -n --arg name "$TEST_NAME" '{
  name: $name,
  category: "daily",
  applicable_break_window: "both",
  always_shown: true
}')"
next_id
req="$(build_call_req "$RPC_ID" "add_habit" "$add_args")"
resp="$(mcp_post "$req")"
result="$(sse_json "$resp")"
[[ -n "$result" ]] || fail 5 "an SSE data: line with a JSON-RPC response" "raw response: $resp"
content_text="$(jq_get "$result" '.result.content[0].text // empty')"
[[ -n "$content_text" ]] || fail 5 "result.content[0].text present" "$result"
NEW_ID="$(jq_get "$content_text" '.id // empty')"
if [[ "$NEW_ID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]; then
  pass 5 "add_habit created habit $NEW_ID"
else
  fail 5 "result.content[0].text | fromjson | .id to be a uuid" "$content_text"
fi

# =============================================================================
# 6. list_habits shows the new habit.
# =============================================================================

next_id
req="$(build_call_req "$RPC_ID" "list_habits" '{"timezone":"UTC"}')"
resp="$(mcp_post "$req")"
result="$(sse_json "$resp")"
[[ -n "$result" ]] || fail 6 "an SSE data: line with a JSON-RPC response" "raw response: $resp"
content_text="$(jq_get "$result" '.result.content[0].text // empty')"
[[ -n "$content_text" ]] || fail 6 "result.content[0].text present" "$result"
found="$(jq_get "$content_text" 'any(.[]; .id == $id and .name == $name)' --arg id "$NEW_ID" --arg name "$TEST_NAME")"
if [[ "$found" == "true" ]]; then
  pass 6 "list_habits includes the newly created habit $NEW_ID"
else
  fail 6 "an element with id=$NEW_ID and name=\"$TEST_NAME\"" "$content_text"
fi

# =============================================================================
# 7. complete_habit succeeds.
# =============================================================================

complete_args="$(jq -n --arg id "$NEW_ID" '{habit_id: $id}')"
next_id
req="$(build_call_req "$RPC_ID" "complete_habit" "$complete_args")"
resp="$(mcp_post "$req")"
result="$(sse_json "$resp")"
[[ -n "$result" ]] || fail 7 "an SSE data: line with a JSON-RPC response" "raw response: $resp"
has_result="$(jq_get "$result" 'has("result")')"
has_error="$(jq_get "$result" 'has("error")')"
is_error_flag="$(jq_get "$result" '.result.isError // false')"
if [[ "$has_result" == "true" && "$has_error" == "false" && "$is_error_flag" != "true" ]]; then
  pass 7 "complete_habit succeeded for $NEW_ID"
else
  fail 7 "result present, no error, and result.isError not true" "$result"
fi

# =============================================================================
# 8. list_habits reflects the completion.
# =============================================================================

next_id
req="$(build_call_req "$RPC_ID" "list_habits" '{"timezone":"UTC"}')"
resp="$(mcp_post "$req")"
result="$(sse_json "$resp")"
[[ -n "$result" ]] || fail 8 "an SSE data: line with a JSON-RPC response" "raw response: $resp"
content_text="$(jq_get "$result" '.result.content[0].text // empty')"
[[ -n "$content_text" ]] || fail 8 "result.content[0].text present" "$result"
completed_ever="$(jq_get "$content_text" '(.[] | select(.id == $id) | .completed_ever) // false' --arg id "$NEW_ID")"
completed_today="$(jq_get "$content_text" '(.[] | select(.id == $id) | .completed_today) // false' --arg id "$NEW_ID")"
if [[ "$completed_ever" == "true" ]]; then
  pass 8 "habit $NEW_ID has completed_ever=true (completed_today=$completed_today, timezone UTC)"
else
  fail 8 "completed_ever == true for id=$NEW_ID" "$content_text"
fi

# =============================================================================
# 9-11. The retired task-named tools are gone (F-03 hard cutover). The MCP SDK
# version served at MCP_URL decides the rejection shape: older SDKs return a
# top-level JSON-RPC error.code -32602, newer SDKs return result.isError=true
# with the same "Tool <name> not found" text in result.content[0].text;
# accept either shape as long as that exact message is present.
# =============================================================================

old_tools=(list_tasks add_task complete_task)
step_num=9
for tool in "${old_tools[@]}"; do
  next_id
  req="$(build_call_req "$RPC_ID" "$tool" '{}')"
  resp="$(mcp_post "$req")"
  result="$(sse_json "$resp")"
  [[ -n "$result" ]] || fail "$step_num" "an SSE data: line with a JSON-RPC response" "raw response: $resp"
  not_found_marker="Tool $tool not found"
  err_code="$(jq_get "$result" '.error.code // empty')"
  err_message="$(jq_get "$result" '.error.message // empty')"
  is_error_flag="$(jq_get "$result" '.result.isError // false')"
  content_message="$(jq_get "$result" '.result.content[0].text // empty')"
  legacy_shape=false
  new_shape=false
  if [[ "$err_code" == "-32602" && "$err_message" == *"$not_found_marker"* ]]; then
    legacy_shape=true
  fi
  if [[ "$is_error_flag" == "true" && "$content_message" == *"$not_found_marker"* ]]; then
    new_shape=true
  fi
  if [[ "$legacy_shape" == true || "$new_shape" == true ]]; then
    pass "$step_num" "$tool is rejected as an unknown tool (Tool $tool not found)"
  else
    fail "$step_num" \
      "error.code == -32602 with error.message containing \"$not_found_marker\", OR result.isError == true with result.content[0].text containing \"$not_found_marker\"" \
      "error.code=$err_code error.message=$err_message result.isError=$is_error_flag result.content[0].text=$content_message"
  fi
  step_num=$((step_num + 1))
done

# =============================================================================
# 12. Optional cleanup: delete the habit this run created.
# =============================================================================

if [[ "$MCP_CLEANUP" == "1" && -n "$SUPABASE_URL" && -n "$SUPABASE_ANON_KEY" ]]; then
  cleanup_body="$(jq -n --arg id "$NEW_ID" '{p_id: $id}')"
  cleanup_body_file="$WORKDIR/cleanup-body"
  http_code="$(curl -sS --max-time 30 -o "$cleanup_body_file" -w '%{http_code}' \
    -H "apikey: $SUPABASE_ANON_KEY" \
    -H "Authorization: Bearer $MCP_JWT" \
    -H "Content-Type: application/json" \
    -d "$cleanup_body" \
    "$SUPABASE_URL/rest/v1/rpc/delete_habit")"
  if [[ "$http_code" =~ ^2[0-9][0-9]$ ]]; then
    pass 12 "cleanup deleted test habit $NEW_ID"
  else
    fail 12 "HTTP 2xx from delete_habit" "HTTP $http_code, body: $(cat "$cleanup_body_file")"
  fi
else
  echo "[12] SKIP cleanup not requested; test habit $NEW_ID (\"$TEST_NAME\") remains."
  echo "     To remove it, re-run with MCP_CLEANUP=1, SUPABASE_URL and SUPABASE_ANON_KEY set,"
  echo "     or delete it from the app."
fi

echo "ALL STEPS PASSED"
