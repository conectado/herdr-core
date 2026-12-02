{
  description = "herdr-core (hc): a terminal runtime for coding agents";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    # vendor/ghostty is a submodule; ghostty-vt builds libghostty-vt from it.
    self.submodules = true;
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      herdr-core =
        pkgs:
        let
          inherit (pkgs) lib;
          cargoToml = lib.importTOML ./crates/herdr-core/Cargo.toml;

          # Ghostty's Zig packages, fetched by Nix: the build sandbox has no network.
          zigDeps = pkgs.callPackage ./vendor/ghostty/build.zig.zon.nix { name = "ghostty-zig-packages"; };
          # crates/ghostty-vt/build.rs runs `$ZIG build ...`.
          zig = pkgs.writeShellScript "zig" ''
            if [ "$1" = build ]; then
              shift
              exec ${pkgs.zig_0_16}/bin/zig build --system ${zigDeps} "$@"
            fi
            exec ${pkgs.zig_0_16}/bin/zig "$@"
          '';
        in
        pkgs.rustPlatform.buildRustPackage {
          pname = "herdr-core";
          inherit (cargoToml.package) version;

          src = lib.cleanSourceWith {
            src = ./.;
            filter =
              path: type:
              !(lib.elem (baseNameOf path) [
                "target"
                "flake.nix"
                "flake.lock"
              ]);
          };

          cargoLock.lockFile = ./Cargo.lock;

          env.ZIG = zig;

          preBuild = ''
            export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-global-cache
          '';

          # The tests start real cores and PTYs.
          doCheck = false;

          postInstall = ''
            ln -s herdr-core $out/bin/hc
          '';

          meta = {
            description = "herdr-core (hc): a terminal runtime for coding agents";
            license = lib.licenses.asl20;
            mainProgram = "hc";
            platforms = systems;
          };
        };
    in
    {
      packages = forAllSystems (pkgs: rec {
        herdr-core = self.lib.herdr-core pkgs;
        default = herdr-core;
      });

      lib.herdr-core = herdr-core;

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          inputsFrom = [ self.packages.${pkgs.stdenv.hostPlatform.system}.herdr-core ];
          packages = with pkgs; [
            zig_0_16
            just
            rust-analyzer
            clippy
            rustfmt
            cargo-deny
          ];
        };
      });
    };
}
