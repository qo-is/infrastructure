consent_attribute=oauth2_consent_prompt_enable

# Kanidm shows the prompt if the attribute is not set.
consent_prompt() {
  api GET "oauth2/$1" | jq --raw-output --arg attribute "$consent_attribute" '.attrs[$attribute][0] // "true"'
}

ensure_consent_prompt() {
  local client=$1 expected=$2
  if [[ $(consent_prompt "$client") != "$expected" ]]; then
    echo "kanidm oauth2 consent: setting prompt of $client to $expected"
    api PATCH "oauth2/$client" --json "$(
      jq --null-input --arg attribute "$consent_attribute" --arg value "$expected" '{attrs: {($attribute): [$value]}}'
    )" >/dev/null
  fi
}

authenticate

jq -r '.clients | to_entries[] | [.key, .value] | @tsv' "$settings" |
  while IFS=$'\t' read -r client expected; do
    ensure_consent_prompt "$client" "$expected"
  done
