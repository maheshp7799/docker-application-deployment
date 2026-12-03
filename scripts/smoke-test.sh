#!/usr/bin/env sh
# End-to-end check of the running stack: web -> api -> mongo.
# Usage: ./scripts/smoke-test.sh [base_url]   (default http://localhost:8080)
set -eu

BASE="${1:-http://localhost:${WEB_PORT:-8080}}"
fail() { echo "FAIL: $*" >&2; exit 1; }

echo "Waiting for $BASE ..."
i=0
until curl -fsS "$BASE/healthz" >/dev/null 2>&1; do
  i=$((i + 1)); [ "$i" -ge 30 ] && fail "web not healthy after 60s"
  sleep 2
done

echo "1. API and database health"
curl -fsS "$BASE/api/health" | grep -q '"db":true' || fail "database not connected"

echo "2. Create a todo"
ID=$(curl -fsS -X POST "$BASE/api/todos" -H 'Content-Type: application/json' \
       -d '{"title":"smoke test"}' | sed -n 's/.*"_id":"\([^"]*\)".*/\1/p')
[ -n "$ID" ] || fail "create did not return an id"

echo "3. Update it"
curl -fsS -X PUT "$BASE/api/todos/$ID" -H 'Content-Type: application/json' \
  -d '{"completed":true}' | grep -q '"completed":true' || fail "update failed"

echo "4. Validation rejects an empty title"
CODE=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/api/todos" \
         -H 'Content-Type: application/json' -d '{}')
[ "$CODE" = "400" ] || fail "expected 400, got $CODE"

echo "5. Delete it"
curl -fsS -X DELETE "$BASE/api/todos/$ID" >/dev/null || fail "delete failed"
CODE=$(curl -s -o /dev/null -w '%{http_code}' "$BASE/api/todos/$ID")
[ "$CODE" = "404" ] || fail "expected 404 after delete, got $CODE"

echo "6. UI is served"
curl -fsS "$BASE/" | grep -q "Docker Application Deployment" || fail "UI not served"

echo "All smoke tests passed."
