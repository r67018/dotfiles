{ config, pkgs, lib, ... }:
let
  primaryUser = config.system.primaryUser;
  version = "1.8.0";

  # Official release ZIP (https://github.com/yksr-melt/Meltype/releases/tag/v${version}).
  # The bundle is ad-hoc signed; keep it byte-for-byte (dontFixup) so the signature stays valid.
  meltypeDist = pkgs.stdenvNoCC.mkDerivation {
    pname = "meltype-mac-dist";
    inherit version;
    src = pkgs.fetchurl {
      url = "https://github.com/yksr-melt/Meltype/releases/download/v${version}/Meltype-${version}-mac.zip";
      sha256 = "6e2c167c7f34bd6dd08ce5bfba79fa52aa9755426d2510a0ae6dff65472b305a";
    };
    nativeBuildInputs = [ pkgs.unzip ];
    sourceRoot = ".";
    dontConfigure = true;
    dontBuild = true;
    dontFixup = true;
    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -a Meltype-mac $out/Meltype-mac
      runHook postInstall
    '';
  };
in
{
  # Meltype is an input method, so macOS needs a real bundle in ~/Library/Input Methods
  # (not a symlink into /nix/store). Run the official installer from the pinned release,
  # which validates the signature, swaps the bundle in place, registers the input source
  # and restarts the IME without detaching the current input session. Skipped when the
  # installed version already matches. mkBefore so it runs before the re-registration
  # block in common.nix.
  system.activationScripts.postActivation.text = lib.mkBefore ''
    echo "Checking Meltype ${version}..." >&2
    meltype_app="/Users/${primaryUser}/Library/Input Methods/Meltype.app"
    meltype_installed="$(/usr/bin/defaults read "$meltype_app/Contents/Info" CFBundleShortVersionString 2>/dev/null || true)"
    if [ "$meltype_installed" != "${version}" ]; then
      echo "Installing Meltype ${version} (installed: ''${meltype_installed:-none})..." >&2
      sudo -u "${primaryUser}" /usr/bin/env -i \
        HOME="/Users/${primaryUser}" USER="${primaryUser}" \
        PATH=/usr/bin:/bin:/usr/sbin:/sbin \
        /bin/bash "${meltypeDist}/Meltype-mac/install.sh" \
        || echo "warning: Meltype install failed; see output above" >&2
    fi
  '';
}
