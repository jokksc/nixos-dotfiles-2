# Herdr desktop GUI app (https://herdr.dev), packaged from upstream's
# prebuilt release binary — same approach as their install.sh, but
# declarative. The GUI lives in a separate repo from the core runtime
# (github:herdrdev/herdr-app), and herdr-nix's flake only packages the
# core, so this derivation fills the gap.
#
# Version + hash are pinned to https://releases.herdr.dev/app/latest.json;
# bump both when a new release lands.
{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  vulkan-loader,
  wayland,
  libGL,
  libxkbcommon,
  libpulseaudio,
}:

stdenvNoCC.mkDerivation rec {
  pname = "herdr-app";
  version = "0.1.18";

  src = fetchurl {
    url = "https://releases.herdr.dev/app/${version}/herdr-app-linux-x86_64.tar.gz";
    hash = "sha256-ihHt153UCzSfcobPUZELYuIRNtr48DAFqf0sTcWDD4M=";
  };

  sourceRoot = "herdr-app";

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
  ];
  buildInputs = [
    wayland
    libGL
    libxkbcommon
    libpulseaudio
  ];

  installPhase = ''
    runHook preInstall

    install -Dm755 herdr-app $out/bin/herdr-app
    install -Dm644 herdr-app.svg $out/share/icons/hicolor/scalable/apps/herdr-app.svg
    install -Dm644 LICENSE $out/share/licenses/herdr-app/LICENSE
    install -Dm644 THIRD-PARTY-NOTICES $out/share/licenses/herdr-app/THIRD-PARTY-NOTICES

    # The tarball ships no desktop entry, so create one.
    install -Dm644 /dev/stdin $out/share/applications/herdr-app.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Herdr
Comment=Desktop app for terminals and coding agents
Exec=herdr-app
Icon=herdr-app
Categories=Development;System;TerminalEmulator;
EOF

    # The app renders via Vulkan and dlopens libwayland-client at runtime
    # (gpui does not hard-link them, so autoPatchelfHook can't see these),
    # hence the LD_LIBRARY_PATH. The GL/wayland/vulkan libs it loads must
    # match the system's NVIDIA driver stack (see the niri comment in
    # flake.nix for why nixpkgs follows).
    wrapProgram $out/bin/herdr-app \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [
        wayland
        vulkan-loader
      ]}

    runHook postInstall
  '';

  meta = {
    description = "Herdr desktop app for terminals and coding agents";
    homepage = "https://herdr.dev";
    license = lib.licenses.asl20;
    platforms = [ "x86_64-linux" ];
    mainProgram = "herdr-app";
  };
}
