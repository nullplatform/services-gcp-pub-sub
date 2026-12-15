#!/usr/bin/env bats
# Unit tests for scripts/write_link_outputs: what it patches on the link.
# tofu and np are stubbed; nothing reaches GCP or nullplatform.

setup() {
  export SCRIPT="$BATS_TEST_DIRNAME/../scripts/write_link_outputs"
  export OUTPUT_DIR="$BATS_TEST_TMPDIR"
  export CONTEXT='{"link":{"id":"d3dee4c4-0000-0000-0000-000000000000"}}'
  export PATCH_FILE="$BATS_TEST_TMPDIR/patch.json"
  np() { # np link patch --id <id> --body <json>
    while [ $# -gt 0 ]; do
      [ "$1" = "--body" ] && printf '%s' "$2" > "$PATCH_FILE"
      shift
    done
  }
  export -f np
}

tofu_outputs() { # <json of tofu output -json>
  export TOFU_OUTPUTS="$1"
  tofu() { printf '%s' "$TOFU_OUTPUTS"; }
  export -f tofu
}

@test "publish-only link: no empty subscription attributes are sent" {
  tofu_outputs '{"granted_to":{"value":["principal://a"]},"roles":{"value":["roles/pubsub.publisher on t"]},"subscription":{"value":""},"dead_letter_subscription":{"value":""}}'
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  run jq -c '.attributes | keys' "$PATCH_FILE"
  [ "$output" = '["granted_to","roles"]' ]
}

@test "subscribe link: the subscription is sent, an empty dead letter is not" {
  tofu_outputs '{"granted_to":{"value":["principal://a"]},"roles":{"value":["roles/pubsub.subscriber on s"]},"subscription":{"value":"projects/p/subscriptions/s"},"dead_letter_subscription":{"value":""}}'
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  run jq -c '.attributes | {subscription, dl: has("dead_letter_subscription")}' "$PATCH_FILE"
  [ "$output" = '{"subscription":"projects/p/subscriptions/s","dl":false}' ]
}

@test "dead letter on: both subscriptions are sent" {
  tofu_outputs '{"granted_to":{"value":["principal://a"]},"roles":{"value":["r"]},"subscription":{"value":"projects/p/subscriptions/s"},"dead_letter_subscription":{"value":"projects/p/subscriptions/s-dlq"}}'
  run bash "$SCRIPT"
  [ "$status" -eq 0 ]
  run jq -r '.attributes.dead_letter_subscription' "$PATCH_FILE"
  [ "$output" = "projects/p/subscriptions/s-dlq" ]
}

@test "no principal granted: nothing is patched and the step fails" {
  tofu_outputs '{"granted_to":{"value":[]},"roles":{"value":[]}}'
  run bash "$SCRIPT"
  [ "$status" -eq 1 ]
  [ ! -f "$PATCH_FILE" ]
}
