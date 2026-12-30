#!/usr/bin/env bats
# Unit tests for scripts/build_context: the topic and link inputs it hands to
# OpenTofu. np is stubbed; nothing reaches GCP or nullplatform.

setup() {
  export SCRIPT="$BATS_TEST_DIRNAME/../scripts/build_context"
  export SERVICE_PATH="$BATS_TEST_DIRNAME/.."
  export VALUES="$BATS_TEST_TMPDIR/values.yaml"
  printf 'project_id: "acme-project"\nlocation: "us-east1"\ntfstate_bucket: "acme-tfstate"\n' > "$VALUES"
  np() { echo '{"results":[]}'; }
  export -f np
  # Pub/Sub API stub: an access token from the metadata server and the topic's
  # labels from TOPIC_LABELS (or a failed read with TOPIC_READ_FAILS).
  export TOPIC_LABELS='{}'
  curl() {
    case "$*" in
      *metadata.google.internal*) echo '{"access_token":"test-token"}' ;;
      *pubsub.googleapis.com/v1/projects/*/topics/*)
        if [ -n "${TOPIC_READ_FAILS:-}" ]; then echo "403 Forbidden" >&2; return 22; fi
        echo "{\"labels\":${TOPIC_LABELS}}" ;;
      *) return 1 ;;
    esac
  }
  export -f curl
  gcloud() { return 1; }
  export -f gcloud
  export SERVICE_ID_VAL="3f887d63-bed5-4dbb-a522-861c854cfd6d"
  export SERVICE="{\"id\":\"$SERVICE_ID_VAL\",\"slug\":\"Order Events\",\"attributes\":{}}"
}

tofu_vars() { bash -c 'source "$SCRIPT" >/dev/null && echo "$TOFU_VARIABLES"'; }
link_vars() {
  bash -c 'source "$SCRIPT" >/dev/null && jq -nc --arg a "$LINK_ACCESS" --arg d "$LINK_DELIVERY" --arg s "$LINK_SUBSCRIPTION_NAME" \
    --arg f "$LINK_FILTER" --arg o "$LINK_ORDERING" --arg sa "$APP_K8S_SERVICE_ACCOUNT" --arg ns "$APP_K8S_NAMESPACE" \
    "{access: \$a, delivery: \$d, subscription: \$s, filter: \$f, ordering: \$o, sa: \$sa, ns: \$ns}"'
}

service_context() { # <parameters> [stored attributes] [type]
  local svc stored="${2:-}"
  [ -z "$stored" ] && stored='{}'
  svc=$(echo "$SERVICE" | jq -c --argjson a "$stored" '.attributes = $a')
  export CONTEXT="{\"type\":\"${3:-create}\",\"service\":$svc,\"parameters\":$1}"
}
link_context() { # <parameters> [stored link attributes] [type]
  export ACTION_SOURCE=link
  export CONTEXT="{\"type\":\"${3:-create}\",\"service\":$SERVICE,\"link\":{\"id\":\"9a1b2c3d-0000-4000-8000-000000000001\",\"entity_nrn\":\"organization=1:account=2:namespace=3:application=123\",\"dimensions\":{\"environment\":\"development\"},\"attributes\":${2:-$1}},\"parameters\":$1}"
}

# --- service ----------------------------------------------------------------

@test "service: a created topic is named after the service slug" {
  service_context '{}'
  run tofu_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .mode)" = "create" ]
  [ "$(echo "$output" | jq -r .topic_name)" = "np-ps-order-events-3f887d63" ]
  [ "$(echo "$output" | jq -r .restrict_to_region)" = "true" ]
  [ "$(echo "$output" | jq -r .message_retention_days)" = "0" ]
}

@test "service: the stored topic is kept on update" {
  service_context '{"message_retention_days":7}' '{"mode":"create","topic_id":"projects/acme-project/topics/np-ps-old-name-3f887d63"}' update
  run tofu_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .topic_name)" = "np-ps-old-name-3f887d63" ]
  [ "$(echo "$output" | jq -r .message_retention_days)" = "7" ]
}

@test "service: a stored topic this service did not issue is refused" {
  service_context '{}' '{"mode":"create","topic_id":"projects/acme-project/topics/payments"}' update
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"was not issued by this service"* ]]
}

@test "service: topic retention over 31 days fails" {
  service_context '{"message_retention_days":40}'
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"invalid message_retention_days"* ]]
}

@test "service: import references the existing topic, in another project too" {
  service_context '{"mode":"import","existing_topic":"projects/other-project/topics/payments"}'
  run tofu_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .mode)" = "import" ]
  [ "$(echo "$output" | jq -r .existing_topic)" = "projects/other-project/topics/payments" ]
  [ "$(echo "$output" | jq -r .topic_name)" = "" ]
}

@test "service: create imports when the platform already stored the specification's defaults" {
  # The platform holds the defaults in .service.attributes before the create
  # action runs; the action's parameters carry what was asked for.
  service_context '{"mode":"import","existing_topic":"projects/other-project/topics/payments","restrict_to_region":true,"message_retention_days":0}' '{"mode":"create","existing_topic":"","restrict_to_region":true,"message_retention_days":0}' create
  run tofu_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .mode)" = "import" ]
  [ "$(echo "$output" | jq -r .existing_topic)" = "projects/other-project/topics/payments" ]
}

@test "service: import without a full topic name fails" {
  service_context '{"mode":"import","existing_topic":"payments"}'
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"must be projects/<project>/topics/<name>"* ]]
}

@test "service: an imported topic cannot be re-pointed on update" {
  service_context '{"existing_topic":"projects/other-project/topics/refunds"}' '{"mode":"import","topic_id":"projects/other-project/topics/payments"}' update
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"cannot change"* ]]
}

@test "service: the mode cannot change on update" {
  service_context '{"mode":"import","existing_topic":"projects/other-project/topics/payments"}' '{"mode":"create","topic_id":"projects/acme-project/topics/np-ps-order-events-3f887d63"}' update
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"cannot change to 'import'"* ]]
}

@test "service: delete of an imported service keeps its mode and topic over the defaults it is sent" {
  # The platform sends a delete with the specification's defaults as parameters.
  service_context '{"mode":"create","existing_topic":"","restrict_to_region":true,"message_retention_days":0}' '{"mode":"import","existing_topic":"projects/other-project/topics/payments","topic_id":"projects/other-project/topics/payments"}' delete
  run tofu_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .mode)" = "import" ]
  [ "$(echo "$output" | jq -r .existing_topic)" = "projects/other-project/topics/payments" ]
  [ "$(echo "$output" | jq -r .topic_name)" = "" ]
}

@test "service: delete of a created service keeps its stored topic" {
  service_context '{"mode":"create","existing_topic":""}' '{"mode":"create","topic_id":"projects/acme-project/topics/np-ps-old-name-3f887d63"}' delete
  run tofu_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .mode)" = "create" ]
  [ "$(echo "$output" | jq -r .topic_name)" = "np-ps-old-name-3f887d63" ]
}

@test "service: delete of an imported topic no longer allowed still proceeds" {
  # A topic of the platform's project without the import label: refused on
  # create, but its service can still be deleted.
  service_context '{"mode":"create","existing_topic":""}' '{"mode":"import","existing_topic":"projects/acme-project/topics/payments","topic_id":"projects/acme-project/topics/payments"}' delete
  run tofu_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .existing_topic)" = "projects/acme-project/topics/payments" ]
}

@test "service: a stored project that differs from the configuration is refused" {
  service_context '{}' '{"mode":"create","project_id":"another-project","topic_id":"projects/another-project/topics/np-ps-order-events-3f887d63"}' update
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"Refusing to act on another project"* ]]
}

# --- link -------------------------------------------------------------------

@test "link: publish is the default, granted to the app's per-environment identity" {
  link_context '{}'
  run link_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .access)" = "publish" ]
  [ "$(echo "$output" | jq -r .sa)" = "np-123-development" ]
  [ "$(echo "$output" | jq -r .ns)" = "nullplatform" ]
}

@test "link: subscribe derives a subscription name per service and link" {
  link_context '{"access":"subscribe"}'
  run link_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .subscription)" = "np-ps-order-events-3f887d63-9a1b2c3d" ]
  [ "$(echo "$output" | jq -r .delivery)" = "pull" ]
}

@test "link: an unknown access fails" {
  link_context '{"access":"admin"}'
  run link_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"invalid access"* ]]
}

@test "link: push needs an https endpoint" {
  link_context '{"access":"subscribe","delivery":"push","push_endpoint":"http://orders.example.com/pubsub"}'
  run link_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"https:// URL"* ]]
}

@test "link: push with an https endpoint works and warns without a push service account" {
  link_context '{"access":"subscribe","delivery":"push","push_endpoint":"https://orders.example.com/pubsub"}'
  run link_vars
  [ "$status" -eq 0 ]
  [[ "$output" == *"push_service_account is not set"* ]]
}

@test "link: exactly-once with push fails" {
  link_context '{"access":"subscribe","delivery":"push","push_endpoint":"https://orders.example.com/pubsub","enable_exactly_once_delivery":true}'
  run link_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"pull only"* ]]
}

@test "link: dead letter attempts must be 0 or 5-100" {
  link_context '{"access":"subscribe","dead_letter_max_attempts":3}'
  run link_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"invalid dead_letter_max_attempts"* ]]
}

@test "link: ack deadline outside 10-600 fails" {
  link_context '{"access":"subscribe","ack_deadline_seconds":900}'
  run link_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"invalid ack_deadline_seconds"* ]]
}

@test "link: filter and ordering keep their stored values on update" {
  link_context '{"access":"subscribe","filter":"attributes.type = \"refund\"","enable_message_ordering":false}' \
               '{"access":"subscribe","filter":"attributes.type = \"order\"","enable_message_ordering":true}'
  run link_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .filter)" = 'attributes.type = "order"' ]
  [ "$(echo "$output" | jq -r .ordering)" = "true" ]
}

@test "link: unlink from an imported topic no longer allowed still proceeds" {
  # A topic of the platform's project without the import label: the unlink
  # removes the link's own access and subscription, never the topic.
  SERVICE=$(echo "$SERVICE" | jq -c '.attributes = {"mode":"import","existing_topic":"projects/acme-project/topics/payments","topic_id":"projects/acme-project/topics/payments"}')
  link_context '{"access":"subscribe"}' '{"access":"subscribe"}' delete
  run link_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .access)" = "subscribe" ]
}

@test "link: a new link to an imported topic no longer allowed is refused" {
  SERVICE=$(echo "$SERVICE" | jq -c '.attributes = {"mode":"import","existing_topic":"projects/acme-project/topics/payments","topic_id":"projects/acme-project/topics/payments"}')
  link_context '{"access":"subscribe"}'
  run link_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"only topics labeled nullplatform-importable=true"* ]]
}

@test "link: a link without the environment dimension fails" {
  export ACTION_SOURCE=link
  export CONTEXT="{\"type\":\"create\",\"service\":$SERVICE,\"link\":{\"id\":\"l-1\",\"entity_nrn\":\"organization=1:account=2:namespace=3:application=123\",\"dimensions\":{},\"attributes\":{}},\"parameters\":{}}"
  run link_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"has no 'environment' dimension"* ]]
}

# --- CMEK -------------------------------------------------------------------

@test "service: the platform's KMS key encrypts created topics" {
  printf 'kms_key_name: "projects/acme-security/locations/us-east1/keyRings/pubsub/cryptoKeys/topics"\n' >> "$VALUES"
  service_context '{}'
  run tofu_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .kms_key_name)" = "projects/acme-security/locations/us-east1/keyRings/pubsub/cryptoKeys/topics" ]
}

@test "service: the KMS key comes from the platform, never from the service's parameters" {
  service_context '{"kms_key_name":"projects/evil-project/locations/global/keyRings/r/cryptoKeys/k"}'
  run tofu_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .kms_key_name)" = "" ]
}

@test "service: a malformed KMS key fails" {
  export PUBSUB_KMS_KEY_NAME="my-key"
  service_context '{}'
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"kms_key_name 'my-key' must be"* ]]
}

# --- import policy ----------------------------------------------------------

@test "service: importing another service's topic (np-ps-*) fails" {
  service_context '{"mode":"import","existing_topic":"projects/other-project/topics/np-ps-payments-1a2b3c4d"}'
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"belongs to a nullplatform Pub/Sub service"* ]]
}

@test "service: importing a topic of the platform's project fails unless labeled" {
  service_context '{"mode":"import","existing_topic":"projects/acme-project/topics/legacy-events"}'
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"only topics labeled nullplatform-importable=true"* ]]
}

@test "service: a topic of the platform's project labeled nullplatform-importable=true can be imported" {
  export TOPIC_LABELS='{"nullplatform-importable":"true","team":"payments"}'
  service_context '{"mode":"import","existing_topic":"projects/acme-project/topics/legacy-events"}'
  run tofu_vars
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq -r .mode)" = "import" ]
}

@test "service: a label with another value does not allow the import" {
  export TOPIC_LABELS='{"nullplatform-importable":"false"}'
  service_context '{"mode":"import","existing_topic":"projects/acme-project/topics/legacy-events"}'
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"labeled nullplatform-importable=true"* ]]
}

@test "service: a topic of the platform's project whose labels cannot be read is not imported" {
  export TOPIC_READ_FAILS=1
  service_context '{"mode":"import","existing_topic":"projects/acme-project/topics/legacy-events"}'
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"its labels could not be read"* ]]
}

@test "service: with importable_topics set, the label does not override the list" {
  export PUBSUB_IMPORTABLE_TOPICS="projects/other-project/topics/payments"
  export TOPIC_LABELS='{"nullplatform-importable":"true"}'
  service_context '{"mode":"import","existing_topic":"projects/acme-project/topics/legacy-events"}'
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"not in importable_topics"* ]]
}

@test "service: a listed topic of the platform's project can be imported" {
  printf 'importable_topics: "projects/acme-project/topics/legacy-events, projects/other-project/topics/payments"\n' >> "$VALUES"
  service_context '{"mode":"import","existing_topic":"projects/acme-project/topics/legacy-events"}'
  run tofu_vars
  [ "$status" -eq 0 ]
}

@test "service: with importable_topics set, an unlisted topic fails in any project" {
  export PUBSUB_IMPORTABLE_TOPICS="projects/other-project/topics/payments"
  service_context '{"mode":"import","existing_topic":"projects/other-project/topics/refunds"}'
  run tofu_vars
  [ "$status" -ne 0 ]
  [[ "$output" == *"not in importable_topics"* ]]
}
