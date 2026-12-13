# Google Antigravity CLI (agy) for belvedere.
#
# Package comes from nixpkgs. Remote Control の常駐は agy 自身の
# `agy remote-control start`（~/.config/systemd/user に store パスを直書きしたユニットを作る）
# を使わず、同じ処理（`agy remote-control serve`）を宣言的な user service として動かす。
# ryosei は users.users.ryosei.linger = true（gemini-desktop-commander.nix）なので、
# ログインしなくても起動時に立ち上がる。
#
# Google アカウントのサインインは手動（ブラウザ認証）。認証情報は ~/.gemini に置かれ、
# このリポジトリにも Nix store にも入らない。未サインインの間は serve が失敗して
# 30 秒ごとに再試行し、サインイン後は自動で接続される。
# インスタンス名は ~/.gemini/config/config.json の cliRemoteControlHostname（belvedere）。
{ pkgs, ... }:
{
  environment.systemPackages = [ pkgs.antigravity-cli ];

  systemd.user.services.antigravity-remote-control = {
    description = "Antigravity CLI remote-control daemon (headless)";
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    wantedBy = [ "default.target" ];
    path = [ "/run/current-system/sw" "/etc/profiles/per-user/ryosei" ];
    serviceConfig = {
      Type = "simple";
      WorkingDirectory = "%h";
      ExecStart = "${pkgs.antigravity-cli}/bin/agy remote-control serve";
      Restart = "always";
      RestartSec = 30;
      TimeoutStopSec = 30;
    };
  };
}
