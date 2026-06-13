{
  description = "Nix flake for ZenNotes";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs, ... }:
    let
      supportedSystems = [
        "x86_64-linux"
        "aarch64-linux"
        "x86_64-darwin"
        "aarch64-darwin"
      ];

      forAllSystems =
        f:
        builtins.listToAttrs (
          map (system: {
            name = system;
            value = f system;
          }) supportedSystems
        );

      pkgsFor =
        system:
        import nixpkgs {
          inherit system;
        };

      zennotesVersion = "2.3.0";
      zennotesRev = "ba98a6d2";

      appFor = pkg: {
        type = "app";
        program = "${pkg}/bin/${pkg.meta.mainProgram}";
        meta = {
          inherit (pkg.meta) description;
        };
      };
    in
    {
      packages = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
          zennotesSrc = pkgs.fetchFromGitHub {
            owner = "ZenNotes";
            repo = "zennotes";
            rev = zennotesRev;
            hash = "sha256-N2qioSecrs9qOqLNto/7GayqPVWpAyeSxyab/LRECYM=";
          };
          callZenNotes =
            target:
            pkgs.callPackage ./package.nix {
              src = zennotesSrc;
              version = zennotesVersion;
              inherit target;
            };
          zennotes = callZenNotes "server";
          zennotes-desktop = callZenNotes "desktop";
        in
        {
          default = zennotes;
          zennotes = zennotes;
          server = zennotes;
          desktop = zennotes-desktop;
          zennotes-desktop = zennotes-desktop;
        }
      );

      apps = forAllSystems (
        system:
        let
          packages = self.packages.${system};
        in
        {
          default = appFor packages.default;
          zennotes = appFor packages.zennotes;
          server = appFor packages.server;
          desktop = appFor packages.desktop;
          zennotes-desktop = appFor packages.zennotes-desktop;
        }
      );
    };
}
