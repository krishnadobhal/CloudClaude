#!/usr/bin/env bash
# serve: start the browser terminal. run <account>: start Claude Code for that account.
set +x
set -euo pipefail

token=$(< /run/secrets/web.token)
[[ $token =~ ^[0-9a-f]{64}$ ]] || { echo 'web.token must hold one 64-character lowercase hex token.' >&2; exit 2; }

if [[ ${1:-} == serve ]]; then
    # Browser login: user "claude", password = the token. -a lets ?arg=<account> pick the route.
    exec ttyd -W -a -O -p 7681 -c "claude:$token" /usr/local/bin/web.sh run
fi

account=${2:-work}
[[ $account =~ ^[a-z][a-z0-9-]*$ ]] || { echo 'Bad account name.'; sleep 5; exit 2; }
export ANTHROPIC_BASE_URL=http://ingress:8318
export ANTHROPIC_AUTH_TOKEN=$token
export ANTHROPIC_API_KEY=""
export ANTHROPIC_CUSTOM_HEADERS="X-CloudClaude-Account: $account"
export CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1
export CLAUDE_CONFIG_DIR="$HOME/.claude_gateway_$account"
exec claude
