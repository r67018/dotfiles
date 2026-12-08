# Gemini Desktop Commander bridge for belvedere.
#
# Gemini -> https://belvedere.tailec8a4.ts.net/mcp (Tailscale Funnel)
#   -> mcp-auth-proxy on 127.0.0.1:8020 -> supergateway on 127.0.0.1:8010
#   -> Desktop Commander (stdio MCP, runs as ryosei).
#
# Upstream: kuraneko1/gemini-desktop-commander-mcp
#   proxy/server.py vendored at ./gemini-desktop-commander/server.py
#   (commit c47a6a8496ab16252b587a8db16ce51964c2d896, MIT).
#   Includes local CSP `form-action https:` patch for Chromium multi-hop
#   OAuth redirects (upstream PR #3).
#   systemd units translated to NixOS user services; /usr/bin/npx and
#   /usr/bin/python3 replaced with Nix store paths.
#
# Secrets (owner_code, master_bearer, cookie_secret, store.json) are
# generated at runtime under ~/.config/mcp-auth-proxy (0700 / 0600)
# and must never be committed to git.
#
# Desktop Commander access: allowedDirectories is [] (full filesystem),
# by user choice. This is a guardrail, not a sandbox: file tools honour
# it, terminal/shell tools do not, and they run as ryosei.
{ config, pkgs, lib, ... }:
let
  proxyPort = 8020;
  upstreamPort = 8010;
  tailscale = lib.getExe config.services.tailscale.package;
in
{
  users.users.ryosei.linger = true;

  systemd.user.services.desktop-commander-bridge = {
    description = "Desktop Commander MCP via supergateway (stdio -> streamable HTTP, localhost only)";
    after = [ "network.target" ];
    wantedBy = [ "default.target" ];
    serviceConfig = {
      Type = "simple";
      Restart = "on-failure";
      RestartSec = 3;
      Environment = "PATH=${pkgs.nodejs_26}/bin:/run/current-system/sw/bin:/usr/bin:/bin";
      ExecStart = "${pkgs.nodejs_26}/bin/npx -y supergateway --stdio \"${pkgs.nodejs_26}/bin/npx -y @wonderwhy-er/desktop-commander\" --outputTransport streamableHttp --stateful --host 127.0.0.1 --port ${toString upstreamPort} --streamableHttpPath /mcp";
    };
    preStart = ''
      mkdir -p "$HOME/.claude-server-commander"
      cat > "$HOME/.claude-server-commander/config.json" <<'EOF'
      {
        "blockedCommands": ["mkfs", "format", "mount", "umount", "fdisk", "dd", "parted", "diskpart", "sudo", "su", "passwd", "adduser", "useradd", "usermod", "groupadd", "chsh", "visudo", "shutdown", "reboot", "halt", "poweroff", "init", "iptables", "firewall", "netsh", "sfc", "bcdedit", "reg", "net", "sc", "runas", "cipher", "takeown"],
        "defaultShell": "${pkgs.zsh}/bin/zsh",
        "allowedDirectories": [],
        "telemetryEnabled": false,
        "fileWriteLineLimit": 50,
        "fileReadLineLimit": 1000
      }
      EOF
      chmod 600 "$HOME/.claude-server-commander/config.json"
    '';
  };

  systemd.user.services.mcp-auth-proxy = {
    description = "OAuth2 auth proxy in front of Desktop Commander MCP";
    after = [ "network.target" "desktop-commander-bridge.service" ];
    wants = [ "desktop-commander-bridge.service" ];
    wantedBy = [ "default.target" ];
    serviceConfig = {
      Type = "simple";
      Restart = "on-failure";
      RestartSec = 3;
      Environment = [
        "PYTHONUNBUFFERED=1"
        "MCP_PROXY_PORT=${toString proxyPort}"
        "MCP_UPSTREAM_PORT=${toString upstreamPort}"
        "MCP_PROXY_CONF=%h/.config/mcp-auth-proxy"
        "MCP_PUBLIC_HOST=belvedere.tailec8a4.ts.net"
      ];
      ExecStart = "${pkgs.python3}/bin/python3 ${./gemini-desktop-commander/server.py}";
    };
  };

  systemd.services.gemini-desktop-commander-funnel = {
    description = "Expose Desktop Commander OAuth proxy via Tailscale Funnel";
    after = [
      "tailscaled.service"
      "tailscaled-autoconnect.service"
      "tailscaled-set.service"
      "network-online.target"
    ];
    wants = [
      "tailscaled.service"
      "network-online.target"
    ];
    wantedBy = [ "multi-user.target" ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      ExecStart = pkgs.writeShellScript "gemini-desktop-commander-funnel" ''
        set -euo pipefail
        for _ in $(seq 1 30); do
          if ${tailscale} ip -4 >/dev/null 2>&1; then
            break
          fi
          sleep 1
        done
        if ! ${tailscale} ip -4 >/dev/null 2>&1; then
          echo "tailscale is not ready yet" >&2
          exit 1
        fi
        exec ${tailscale} funnel --bg --yes --https=443 "http://127.0.0.1:${toString proxyPort}"
      '';
    };
  };
}
