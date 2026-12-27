{
  outputs =
    { self, ... }@args:
    let
      inputs = (import ./.tack) { overrides = args.tackOverrides or { }; };

      eachSystem =
        f:
        inputs.nixpkgs.lib.genAttrs inputs.nixpkgs.lib.systems.flakeExposed (
          system:
          f {
            inherit system;
            pkgs = inputs.nixpkgs.legacyPackages.${system};
          }
        );
    in
    {
      packages = eachSystem (
        { pkgs, system }:
        {
          default = pkgs.callPackage ./nix/package.nix { inherit (inputs) ags; };

          watch =
            with pkgs;
            let
              ags-bin = lib.getExe ags.packages.${system}.default;
              notifdPkg = ags.packages.${system}.notifd;
              notifdSchemaDir = "${notifdPkg}/share/gsettings-schemas/${notifdPkg.name}/glib-2.0/schemas";
              notifdTypelibDir = "${notifdPkg}/lib/girepository-1.0";
            in
            writeShellScriptBin "watch" ''
              export GSETTINGS_SCHEMA_DIR="${notifdSchemaDir}:''${GSETTINGS_SCHEMA_DIR:-}"
              export GI_TYPELIB_PATH="${notifdTypelibDir}:''${GI_TYPELIB_PATH:-}"

              function toggle-ags() {
                [ "$(${ags-bin} list)" ] && ${ags-bin} quit
                ${ags-bin} run src/ &
              }
              toggle-ags
              while true; do
                ${inotify-tools}/bin/inotifywait \
                  -e modify,create,delete,move \
                  -r ./src \
                  -r ./style.scss \
                  && toggle-ags
              done
            '';
        }
      );

      homeManagerModules = {
        default = self.homeManagerModules.hyprbar;
        hyprbar = import ./nix/home-manager.nix { inherit self; };
      };

      devShells = eachSystem (
        { system, pkgs }:
        {
          default = pkgs.mkShell {
            inputsFrom = [
              self.packages.${system}.default
              self.checks.${system}.pre-commit-check
            ];
            buildInputs = with pkgs; [
              typescript-language-server
              oxlint
            ];
            shellHook = self.checks.${system}.pre-commit-check.shellHook;
          };
        }
      );

      checks = eachSystem (
        { system, pkgs }:
        {
          pre-commit-check = inputs.pre-commit-hooks.lib.${system}.run {
            src = pkgs.lib.cleanSource ./.;
            hooks = {
              prettier.enable = true;
              deadnix.enable = true;
              ripsecrets.enable = true;
              nixfmt-rfc-style.enable = true;
            };
          };
        }
      );
    };
}
