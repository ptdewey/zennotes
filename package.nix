{
  src,
  version,
  target ? "server",
  stdenv,
  lib,
  buildGoModule,
  buildNpmPackage,
  copyDesktopItems,
  electron_41,
  makeDesktopItem,
  makeWrapper,
  nodejs_22,
}:

let
  electron = electron_41;

  npmDepsHash = "sha256-7IpGnxVjaJvfSZyKjOylGMhFqa1bx8Ry5O1yqYfNnCE=";
  goVendorHash = "sha256-wYBF7CjM6AvoWMWql9hFmIaj6pCmli4vOef6POyGkfU=";

  web = buildNpmPackage {
    pname = "zennotes-web";
    inherit src version;
    nodejs = nodejs_22;

    inherit npmDepsHash;
    npmWorkspace = "@zennotes/web";
    npmBuildScript = "build";

    # The root lockfile also contains the Electron desktop workspace. The web
    # build does not need Electron's runtime download, and Nix builds must not
    # fetch it during npm's install hooks.
    ELECTRON_SKIP_BINARY_DOWNLOAD = "1";

    installPhase = ''
      runHook preInstall

      mkdir -p "$out"
      cp -R apps/web/dist/. "$out/"

      runHook postInstall
    '';
  };

  server = buildGoModule {
    pname = "zennotes";
    inherit src version;

    modRoot = "apps/server";
    vendorHash = goVendorHash;

    subPackages = [ "cmd/zennotes-server" ];
    ldflags = [
      "-s"
      "-w"
    ];

    preBuild = ''
      rm -rf web/dist
      mkdir -p web/dist
      cp -R ${web}/. web/dist/
    '';

    meta = {
      description = "ZenNotes monorepo for desktop, web, and self-hosted server builds";
      homepage = "https://zennotes.org";
      license = lib.licenses.mit;
      mainProgram = "zennotes-server";
      platforms = lib.platforms.linux ++ lib.platforms.darwin;
    };
  };

  desktop = buildNpmPackage {
    pname = "zennotes-desktop";
    inherit src version;
    nodejs = nodejs_22;

    inherit npmDepsHash;
    npmWorkspace = "@zennotes/desktop";
    npmBuildScript = "build";

    makeCacheWritable = true;

    nativeBuildInputs = [ makeWrapper ] ++ lib.optionals stdenv.hostPlatform.isLinux [ copyDesktopItems ];

    env = {
      ELECTRON_SKIP_BINARY_DOWNLOAD = "1";
      CSC_IDENTITY_AUTO_DISCOVERY = "false";
    };

    postBuild = ''
      cp -rL ${electron.dist} electron-dist
      chmod -R u+w electron-dist

      npm exec electron-builder --workspace @zennotes/desktop -- \
        --dir \
        -c.electronDist=$PWD/electron-dist \
        -c.electronVersion=${electron.version} \
        -c.mac.identity=null \
        -c.mac.forceCodeSigning=false
    '';

    installPhase = ''
      runHook preInstall
    ''
    + lib.optionalString stdenv.hostPlatform.isLinux ''
      appDir="dist/${if stdenv.hostPlatform.isAarch64 then "linux-arm64-unpacked" else "linux-unpacked"}"
      [ -d "$appDir" ] || { echo "no electron-builder output dir found: $appDir"; exit 1; }

      mkdir -p "$out/share/zennotes-desktop"
      cp -r "$appDir/resources" "$out/share/zennotes-desktop/"

      # The upstream CLI wrapper expects Electron next to the packaged app.
      # In Nix, Electron lives in its own store path, so ship a wrapper that
      # points directly at the Nix-provided Electron binary.
      cat > "$out/share/zennotes-desktop/resources/zen" <<EOF
      #!/bin/sh
      set -e
      SCRIPT_DIR="\$(CDPATH= cd -- "\$(dirname -- "\$0")" && pwd)"
      CLI_JS="\$SCRIPT_DIR/cli.js"
      if [ ! -f "\$CLI_JS" ]; then
        echo "zen: cli.js not found next to wrapper at \$CLI_JS" >&2
        exit 2
      fi
      ELECTRON_RUN_AS_NODE=1 exec ${lib.getExe electron} "\$CLI_JS" "\$@"
      EOF
      chmod +x "$out/share/zennotes-desktop/resources/zen"

      for icon in apps/desktop/build/icons/*.png; do
        size="$(basename "$icon" .png)"
        install -Dm644 "$icon" "$out/share/icons/hicolor/$size/apps/zennotes.png"
      done

      makeWrapper ${lib.getExe electron} "$out/bin/zennotes-desktop" \
        --inherit-argv0 \
        --set ELECTRON_FORCE_IS_PACKAGED 1 \
        --add-flags "$out/share/zennotes-desktop/resources/app.asar" \
        --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-features=WaylandWindowDecorations --enable-wayland-ime=true}}"
    ''
    + lib.optionalString stdenv.hostPlatform.isDarwin ''
      mkdir -p "$out/Applications" "$out/bin"
      cp -r dist/mac*/"ZenNotes.app" "$out/Applications/"
      makeWrapper "$out/Applications/ZenNotes.app/Contents/MacOS/ZenNotes" "$out/bin/zennotes-desktop"
    ''
    + ''
      runHook postInstall
    '';

    desktopItems = [
      (makeDesktopItem {
        name = "zennotes";
        desktopName = "ZenNotes";
        exec = "zennotes-desktop %U";
        terminal = false;
        icon = "zennotes";
        startupWMClass = "ZenNotes";
        comment = "ZenNotes desktop shell";
        categories = [ "Office" ];
        mimeTypes = [
          "text/markdown"
          "x-scheme-handler/zennotes"
        ];
      })
    ];

    meta = {
      description = "ZenNotes desktop shell";
      homepage = "https://github.com/ZenNotes/zennotes";
      license = lib.licenses.mit;
      mainProgram = "zennotes-desktop";
      platforms = electron.meta.platforms;
    };
  };
in
if target == "server" then
  server
else if target == "desktop" then
  desktop
else
  throw "unknown ZenNotes package target: ${target}"
