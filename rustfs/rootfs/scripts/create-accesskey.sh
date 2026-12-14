#!/command/with-contenv bash
# vim: ft=bash
# shellcheck shell=bash

set -euo pipefail

usage() {
    echo "Usage: /scripts/create-accesskey.sh <target-user>" >&2
    echo "Creates a generated RustFS service-account access key for an existing user." >&2
}

if [[ $# -ne 1 ]] || [[ -z "${1}" ]]; then
    usage
    exit 2
fi

target_user=$1
admin_access_key="${RUSTFS_ACCESS_KEY:?RUSTFS_ACCESS_KEY is not set (rustfs-pre did not run)}"
admin_secret_key="${RUSTFS_SECRET_KEY:?RUSTFS_SECRET_KEY is not set (rustfs-pre did not run)}"

response_file=$(mktemp)
trap 'rm -f "${response_file}"' EXIT

payload=$(jq -cn \
    --arg targetUser "${target_user}" \
    '{targetUser: $targetUser}')

http_code=$(
    curl --silent --show-error \
        --connect-timeout 5 \
        --max-time 30 \
        --output "${response_file}" \
        --write-out "%{http_code}" \
        --request PUT \
        "http://127.0.0.1:9000/rustfs/admin/v3/add-service-account" \
        --aws-sigv4 "aws:amz:us-east-1:s3" \
        --user "${admin_access_key}:${admin_secret_key}" \
        --header "Content-Type: application/json" \
        --data-binary "${payload}"
)

if [[ "${http_code}" != 2?? ]]; then
    echo "Failed to create a RustFS access key for '${target_user}' (HTTP ${http_code})." >&2
    if [[ -s "${response_file}" ]]; then
        jq . "${response_file}" 2>/dev/null >&2 || cat "${response_file}" >&2
    fi
    exit 1
fi

echo "Created access key for RustFS user '${target_user}':"
jq . "${response_file}" 2>/dev/null || cat "${response_file}"
