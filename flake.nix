{
  description = "Build tools for AeroSpace";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs =
    { nixpkgs, ... }:
    let
      forAllSystems = nixpkgs.lib.genAttrs [
        "aarch64-darwin"
        "x86_64-darwin"
      ];
    in
    {
      devShells = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          default = pkgs.mkShellNoCC {
            packages = [
              pkgs.bash # script/setup.sh requires bash 5
              pkgs.ruby_3_4 # build-docs.sh. Gemfile requires Ruby 3.x
              pkgs.cargo # build-shell-completion.sh
              pkgs.rustc
              pkgs.fish
              pkgs.git
            ];

            # Xcode and the swiftly toolchain must come from the host. Nix's SDK variables break xcodebuild.
            # swiftly isn't packaged in nixpkgs, and install-from-sources.sh needs brew, so Homebrew goes last on PATH.
            shellHook = ''
              case "''${DEVELOPER_DIR:-}" in /nix/store/*) unset DEVELOPER_DIR ;; esac
              case "''${SDKROOT:-}" in /nix/store/*) unset SDKROOT ;; esac
              unset MACOSX_DEPLOYMENT_TARGET
              for dir in /opt/homebrew/bin /usr/local/bin; do
                if test -x "$dir/brew"; then PATH="$PATH:$dir"; fi
              done
              export PATH
            '';
          };
        }
      );
    };
}
