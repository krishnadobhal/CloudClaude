# CloudClaude

CloudClaude is an independent community project. It is not affiliated with, endorsed by, or supported by Anthropic. Claude and Claude Code are Anthropic products.

Your harness runs Claude Code on each workstation in its local Git checkout. Model requests go through private Tailscale HTTPS to NGINX and CLIProxyAPI on Linux. Each named route uses one Claude subscription login. Each workstation authenticates to the gateway with its own revocable token.

CLIProxyAPI documents Claude OAuth. Anthropic describes subscription OAuth as intended for ordinary use of Claude Code and native Anthropic apps. This private gateway setup is experimental. Verify sign-in and subscription-backed inference with one account before adding more. [CLIProxyAPI OAuth docs](https://help.router-for.me/configuration/provider/claude-code) · [Anthropic authentication guidance](https://code.claude.com/docs/en/legal-and-compliance)

## Architecture

```mermaid
flowchart TD
    Client["Choose an account in your harness or terminal"]
    Claude["Claude Code on your laptop"]
    Repo["Local repo: reads, edits, and tests"]
    Gateway["Linux gateway: Tailscale, NGINX, and CLIProxyAPI"]
    Anthropic["Anthropic Claude"]

    Client --> Claude
    Claude <--> Repo
    Claude <-->|Private HTTPS| Gateway
    Gateway <-->|Selected Claude login| Anthropic
```

Sign in to each Claude account once through your browser. The gateway saves those logins, checks your laptop's token, and streams responses back using the account you selected.

### Using a Windows laptop as the gateway host

Run Docker and the Linux setup below in Ubuntu 24.04 on WSL 2. Keep `/etc/cloudclaude` on the Linux filesystem. When signing in from the same Windows laptop, first try the browser callback directly through WSL's localhost forwarding. The SSH tunnel in step 1 is for a separate browser host.

Run Tailscale Serve on the Windows host. After the Linux health check passes, check the same loopback endpoint from Windows PowerShell, then start Serve from Windows. Keep the laptop awake and Ubuntu running when the other PC needs the gateway. [WSL localhost forwarding](https://learn.microsoft.com/windows/wsl/networking) · [Tailscale and WSL 2](https://tailscale.com/docs/install/windows/wsl2)

```powershell
curl.exe -fsS -H 'X-CloudClaude-Account: work' http://127.0.0.1:8317/healthz
tailscale serve --bg http://127.0.0.1:8317
```

## Quick setup: let Claude Code do it

On the Linux host (or inside WSL), install Claude Code, open a terminal in this folder, and paste the prompt below. Claude first asks how many Claude accounts and PCs you have, then does the setup and stops only when you must sign in to a Claude account. It does not run `tailscale serve` or commit anything.

```text
Set up CloudClaude on this Linux host from README.md in this folder. First ask me three questions and wait for my answers: (a) which Claude accounts to add, as one short lowercase name per login (for example work, personal, team2), (b) how many PCs will connect, and (c) whether I also want the optional browser terminal (the "Use Claude Code in a browser" section) so tailnet devices can use Claude Code without installing anything. Only set up the browser terminal if I say yes. Then run the commands yourself and stop only when I must act.

1. Check Docker Engine 28+, Docker Compose v2, curl, jq and Tailscale. Install what is missing (Docker from Docker's official apt repo) and tell me what you installed.

2. Create /etc/cloudclaude with a config /etc/cloudclaude/<account>.yaml (from gateway.example.yaml) and an oauth/<account> folder for every account. Generate one token per PC with `openssl rand -hex 32`. Put all tokens in every account's access.api-keys and save them to /etc/cloudclaude/pc1.token, pc2.token and so on (mode 0600). If I want the browser terminal, also generate one more token the same way, add it to every account's access.api-keys, and install it with `sudo install -m 0400 -o 1000 -g 1000` as /etc/cloudclaude/web.token. Never print a token. Tell me the file paths instead.

3. Give every account its own gateway-<account> service in compose.yaml, copied from gateway-work and pointing at that account's config and oauth folder. Put every account except the first behind a compose profile. Add every account to the map in ingress.conf, then install it to /etc/cloudclaude/ingress.conf. Run `docker compose config --quiet` and pull the images.

4. Sign in to each account in turn. Do NOT publish port 54545. Feed the callback to the login through a file instead, so a stale browser tab cannot break it:
     : > /tmp/cc-login.in
     (tail -n0 -f /tmp/cc-login.in | docker compose [--profile <account>] run --rm --no-deps -T gateway-<account> ./CLIProxyAPI -config /CLIProxyAPI/config.yaml -claude-login -no-browser) > /tmp/cc-login.log 2>&1 &
   Show me the claude.ai URL from /tmp/cc-login.log. I will sign in (a private window for each new account) and paste you the http://localhost:54545/callback?... address from the browser. The page will say "refused to connect". That is expected. Append the address to /tmp/cc-login.in, confirm "Claude authentication successful", then `pkill -f 'tail -n0 -f /tmp/cc-login.in'`. Check that every account's oauth folder holds a different Claude account.

5. Start every account and the ingress with `docker compose up -d` (add each `--profile`). Run `nginx -t`, check /healthz for every account, and list /v1/models. If I want the browser terminal, also run `docker compose --profile web up -d --build webterm` and check that it is running.

6. Run smoke-linux.sh for each account with model claude-haiku-4-5-20251001 and pc1's token (wrap it in `script -qec` so the token prompt gets input). Report PASS or FAIL per account. A 429 means that Claude account is rate-limited by Anthropic. Report it and do not treat it as a gateway failure.

7. Finish by printing the `tailscale serve --bg http://127.0.0.1:8317` command for me to run, and the environment variables each PC needs for each account (token file paths, not values). If I want the browser terminal, also print `tailscale serve --bg --https=8443 http://127.0.0.1:7681` and the URL `https://<host>.<tailnet>.ts.net:8443/?arg=<account>`, and remind me never to use Funnel for it.
```

On WSL, keep one `wsl -d <distro> -u root -e sleep infinity` session open during setup. WSL stops an idle distro after about 20 seconds and kills background logins.

Sign-in tips:
- Close old claude.ai authorize tabs first. A stale tab that replays an old callback makes the login fail with `State mismatch`.
- Use a private window for the second account, or the browser will reuse the first login.
- The success page says "Powered by ChatGPT". This is a leftover in CLIProxyAPI's page template. The sign-in is still with Claude.

## 1. Set up your first account on Linux

Use a Linux host with Docker Engine 28 or later, Docker Compose v2, Tailscale, Bash, curl, and jq. Copy the deployment files to the host and run these commands from the directory containing `compose.yaml`. Run the file creation commands only on first setup. [Docker port publishing](https://docs.docker.com/engine/network/port-publishing/)

```bash
sudo install -d -m 0700 /etc/cloudclaude /etc/cloudclaude/oauth /etc/cloudclaude/oauth/work
sudo install -m 0644 ingress.conf /etc/cloudclaude/ingress.conf
sudo install -m 0600 gateway.example.yaml /etc/cloudclaude/work.yaml
sudo nano /etc/cloudclaude/work.yaml
```

Generate one independent 64-character lowercase hexadecimal token per PC in your password manager. Enter them under `access.api-keys` in the protected file. These are gateway tokens you generate yourself. Keep credentials out of Git, chat, and shell history.

Start the one-time Claude sign-in. The callback port is published on Linux loopback only while this command runs.

```bash
sudo docker compose config --quiet
sudo docker compose pull
sudo docker compose run --rm --no-deps -p 127.0.0.1:54545:54545 gateway-work \
  ./CLIProxyAPI -config /CLIProxyAPI/config.yaml -claude-login -no-browser
```

On your laptop, open another terminal and run `ssh -N -L 127.0.0.1:54545:127.0.0.1:54545 user@linux-host` with your actual SSH destination. Open the login URL printed by CLIProxyAPI in your laptop browser and sign in with the desired Claude subscription. Once Linux reports success, close the tunnel. The gateway keeps this login under `/etc/cloudclaude/oauth/work`. [CLIProxyAPI remote OAuth flow](https://help.router-for.me/hands-on/tutorial-5#_4-add-oauth-authentication)

## 2. Start private HTTPS and test it

```bash
sudo docker compose up -d
sudo docker compose exec -T ingress nginx -t
curl -fsS --retry 15 --retry-connrefused --retry-delay 1 \
  -H 'X-CloudClaude-Account: work' http://127.0.0.1:8317/healthz
```

Run the following where Tailscale is installed. For a dedicated Linux host, run Serve with `sudo`. For WSL, run it in Windows PowerShell as shown above.

```text
tailscale serve --bg http://127.0.0.1:8317
tailscale serve status
tailscale funnel status
```

Allow only your intended devices to reach the Linux host on TCP 443 using tailnet grants. Join every PC and the Linux host to your tailnet. Confirm the address appears under Serve and is absent from Funnel. Ingress exposes the health, models, Messages, and token-counting routes. Requests with a missing or unknown account selector return HTTP 404. The management API and routine OAuth callback ports stay unexposed. [Tailscale Serve](https://tailscale.com/docs/reference/tailscale-cli/serve) · [Tailscale grants](https://tailscale.com/kb/1324/grants)

Use the HTTPS origin printed by Serve and a model ID available to your subscription. Enter a workstation token when prompted. The smoke test checks authenticated Messages, SSE, token counting, invalid credentials, and management isolation. Repeat after a restart to confirm the saved login survives.

```bash
ORIGIN=https://device.tailnet.ts.net
MODEL=claude-sonnet-4-6
bash smoke-linux.sh "$ORIGIN" "$MODEL" single work
sudo docker compose restart gateway-work
bash smoke-linux.sh "$ORIGIN" "$MODEL" single work
```

## 3. Select the account in your harness

On each workstation, check that `claude --version` works. In your harness, add a Claude Code provider called **Gateway Work** and set its executable to `claude`. Set `CLAUDE_CONFIG_DIR` to a fresh local folder such as `C:\Users\you\.claude_gateway_work` on Windows or `/Users/you/.claude_gateway_work` on macOS. Configure the environment variables below for that provider. [Claude Code gateway setup](https://code.claude.com/docs/en/llm-gateway-connect)

| Variable | Value |
| --- | --- |
| `ANTHROPIC_BASE_URL` | The same Serve HTTPS origin on every PC, without a trailing slash or `/v1` |
| `ANTHROPIC_AUTH_TOKEN` | The token for this PC, marked **Sensitive** |
| `ANTHROPIC_API_KEY` | Empty, to clear any inherited API key |
| `ANTHROPIC_CUSTOM_HEADERS` | `X-CloudClaude-Account: work` |
| `CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC` | `1` |

Open a local repo in your harness and start a new session using **Gateway Work** and the tested model. If your harness supports adding a custom model, enter the full model ID. For a Windows-side check, run the following and enter that PC's token at the secure prompt.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Test-Workstation.ps1 -BaseUrl https://device.tailnet.ts.net -Model claude-sonnet-4-6 -Account work
```

## Use the gateway from Claude Code in a terminal

Complete the one-time browser sign-in on the Linux gateway first. Set `CLOUDCLAUDE_URL` to the private HTTPS origin. The launcher prompts for that machine's gateway token, then starts Claude in the folder you ran it from.

On Windows, add the CloudClaude folder to your **user PATH**. Set the URL once from CMD and reopen your terminal:

```bat
setx CLOUDCLAUDE_URL "https://device.tailnet.ts.net"
```

Then open any local repo and run this in **CMD or PowerShell**:

```text
claude-gateway.cmd work
claude-gateway.cmd personal
```

In CMD you can omit `.cmd`. On macOS or Linux, add these lines to your shell profile once (for example, `~/.zshrc` on macOS). Use your actual gateway URL and CloudClaude folder:

```bash
export CLOUDCLAUDE_URL=https://device.tailnet.ts.net
export PATH="/path/to/CloudClaude:$PATH"
```

Open a new terminal and run `claude-gateway work` or `claude-gateway personal`. Pass extra Claude Code options after the account, for example `work --version`.

## Use Claude Code in a browser (optional)

The `webterm` service runs Claude Code in a container on the gateway host and shows it in a browser terminal ([ttyd](https://github.com/tsl0922/ttyd)). Any device on your tailnet can use it without installing anything. Work happens in a Docker volume (`/workspace`), not on your laptop, so clone a repo from inside the session.

Create one more token for it. Add the same token to `access.api-keys` of every account you want to reach from the browser, then recreate those gateways. The browser login is user `claude` with this token as the password. `1000` is the container's `node` user.

```bash
openssl rand -hex 32 | sudo install -m 0400 -o 1000 -g 1000 /dev/stdin /etc/cloudclaude/web.token
sudo docker compose --profile web up -d --build webterm
tailscale serve --bg --https=8443 http://127.0.0.1:7681
```

Open `https://device.tailnet.ts.net:8443/?arg=work` and replace `work` with another account name to use that route. Do not use Funnel: this page gives a shell and your Claude subscription to whoever can log in. The container has no Docker socket, no capabilities, and a read-only root. Its Claude sign-in state lives in the `home` volume. Run `sudo docker compose --profile web down -v` to delete the workspace.

## 4. Add more accounts

Once the first account passes, repeat the setup for each further account. Pick a lowercase name such as `personal` and create `/etc/cloudclaude/<name>.yaml` and `/etc/cloudclaude/oauth/<name>`. Copy a gateway service in `compose.yaml` to `gateway-<name>` pointing at those paths, with its own compose profile. Add `<name>` to the account map in `ingress.conf`, reinstall it to `/etc/cloudclaude/ingress.conf`, and recreate the ingress service. Sign in to the intended account in the browser, start the service with `sudo docker compose --profile <name> up -d`, and run the smoke test with `single <name>`. Compare the Messages trace index of each account. Each should stay stable when you repeat the check, and the indices should differ between accounts.

Add a **Gateway <Name>** provider in your harness for each account, with its own local config directory and `ANTHROPIC_CUSTOM_HEADERS=X-CloudClaude-Account: <name>`. Pick the desired provider in a new session.

## Verify every local workstation

On each PC, run the local proof script with its own fresh path. Use `proof-pc2` on PC2, `proof-pc3` on PC3, and so on.

```powershell
$proofPath = Join-Path $env:LOCALAPPDATA 'CloudClaude\proof-pc1'
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Local-Proof.ps1 -Action New -Path $proofPath
```

Open the printed folder in your harness on that PC. Add the printed `X-CloudClaude-Proof` header on a new line under the provider's existing `ANTHROPIC_CUSTOM_HEADERS`. Start a fresh local session and send the printed prompt. Check the hostname, actual edit, and local test in the session. Run the verifier from a separate PowerShell terminal.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\Local-Proof.ps1 -Action Verify -Path $proofPath
```

Compare each thread's reported hostname with its verifier output and check that the Git diffs contain distinct markers. On Linux, match each printed proof ID to a successful Messages request with a trace. Remove the proof header from the provider when done and keep the account header.

```bash
PROOF_ID='<printed proof ID>'
sudo docker compose logs --no-color --no-log-prefix ingress |
  grep -F "proof=$PROOF_ID route=messages status=200 trace=" |
  grep -E 'trace=[0-9]{14}-[0-9a-f]{16}-[0-9a-f-]{36}$'
```

## Revoke a workstation token

Remove the PC's token from every served config. Keep at least one valid token per active route. Recreate the changed services with `sudo docker compose up -d --no-deps --force-recreate gateway-work` and the equivalent command for any other changed gateway. Run the workstation check with `-Mode Revoked` and that route's `-Account`. The old token should return HTTP 401. Rerun the active check on the other PC. Shut down a route before clearing its entire access list because CLIProxyAPI treats an empty list as unconfigured. [Tagged access provider](https://github.com/router-for-me/CLIProxyAPI/blob/v8.1.3/internal/access/config_access/provider.go)

To revoke or rotate the browser terminal token, remove it from every served config and recreate those gateways as above. Then stop the terminal with `sudo docker compose --profile web rm -sf webterm` and delete `/etc/cloudclaude/web.token`. To rotate, write a new token with the install command in the browser section, add it to each config, recreate the gateways, and run `sudo docker compose --profile web up -d --force-recreate webterm`. The old token then returns HTTP 401 and the browser login stops accepting it.

## Logging and storage

CLIProxyAPI commercial mode disables request capture. Gateway Docker logs are disabled. Ingress records bounded metadata for requests marked with a valid proof ID. It strips the proof and account headers before forwarding. The gateway mounts only its server configuration and OAuth directory. The optional `webterm` container is separate. Besides the read-only `web.token`, it mounts the `home` volume (Claude Code sign-in state and conversation history) and the `workspace` volume (cloned repos and edits). Both persist across restarts until you run `docker compose --profile web down -v`. Its Docker logs are disabled. Your harness and Claude Code can keep local conversation history. [Tagged middleware wiring](https://github.com/router-for-me/CLIProxyAPI/blob/v8.1.3/internal/api/server.go)
