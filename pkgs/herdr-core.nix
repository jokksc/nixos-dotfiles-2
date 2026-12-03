# herdr-core (`hc`) — the core runtime the herdr-app GUI spawns
# (https://herdr.dev). This is NOT the same thing as the `herdr` CLI from
# the herdrdev/herdr flake: the core is versioned separately (see
# https://releases.herdr.dev/core/latest.json) and validates itself to the
# GUI via `--version` printing "hc <version>", which the flake's binary
# does not. Packaged from upstream's prebuilt release binary (statically
# linked), same approach as their install.sh but declarative.
#
# Version + hash are pinned to https://releases.herdr.dev/core/latest.json;
# bump both when a new release lands.
{
  lib,
  stdenvNoCC,
  fetchurl,
}:

stdenvNoCC.mkDerivation rec {
  pname = "herdr-core";
  version = "0.1.22";

  src = fetchurl {
    url = "https://releases.herdr.dev/core/${version}/herdr-core-linux-x86_64.tar.gz";
    hash = "sha256-MFTsOZLOgMVxXXIcqp3O+mBWch0V3BE/R1CvznY7pd8=";
  };

  sourceRoot = ".";

  installPhase = ''
    runHook preInstall

    # Upstream's installer puts the binary at herdr-core, with hc beside it
    # (the GUI looks up `hc` and checks that `hc --version` starts with "hc ").
    install -Dm755 herdr-core $out/bin/herdr-core
    ln -s herdr-core $out/bin/hc
    install -Dm644 LICENSE $out/share/licenses/herdr-core/LICENSE
    install -Dm644 THIRD-PARTY-NOTICES $out/share/licenses/herdr-core/THIRD-PARTY-NOTICES

    runHook postInstall
  '';

  meta = {
    description = "herdr-core (hc) — core runtime for the Herdr desktop app";
    homepage = "https://herdr.dev";
    license = lib.licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "hc";
  };
}
