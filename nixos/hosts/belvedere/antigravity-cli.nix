# Google Antigravity CLI (agy) for belvedere.
#
# Package comes from nixpkgs. Remote Control の常駐は後続で追加する。
{ pkgs, ... }:
{
  environment.systemPackages = [ pkgs.antigravity-cli ];
}
