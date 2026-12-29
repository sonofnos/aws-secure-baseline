#!/usr/bin/env bash
# Runs terraform validate and terraform test in every module and in the stack.
# Set TF_PLUGIN_DIR to a local provider mirror if the registry is slow or blocked.
set -euo pipefail
cd "$(dirname "$0")/.."

init_args=(-backend=false -input=false)
if [[ -n "${TF_PLUGIN_DIR:-}" ]]; then init_args+=("-plugin-dir=${TF_PLUGIN_DIR}"); fi

status=0

# terraform test cannot assert that a resource does not exist, so this one
# structural rule is checked with grep: the database module defines no egress.
if grep -nE 'egress' modules/data/main.tf | grep -vE '^\s*[0-9]+:\s*#'; then
  echo "modules/data must not define egress rules" >&2
  status=1
fi
for dir in modules/audit modules/network modules/edge modules/data modules/access modules/vpn stack envs/dev envs/prod; do
  echo "== $dir"
  (
    cd "$dir"
    terraform init "${init_args[@]}" >/dev/null
    terraform validate
    if [[ -d tests ]] && ls tests/*.tftest.hcl >/dev/null 2>&1; then terraform test; fi
  ) || status=1
done
exit $status
