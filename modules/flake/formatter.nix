{
  perSystem =
    { inputs', pkgs, ... }:
    {
      formatter = pkgs.nixfmt-tree.override {
        runtimeInputs = with pkgs; [
          keep-sorted
          inputs'.nib.packages.default
          nixfmt
          ruff
          shfmt
          stylua
        ];
        settings = {
          on-unmatched = "info";
          tree-root-file = "flake.nix";
          excludes = [ "secrets/*" ];

          formatter = {
            keep-sorted = {
              command = "keep-sorted";
              includes = [ "*" ];
            };
            nib = {
              command = "nib";
              options = [
                "check"
                "--only=unused-binding,unused-named-parameter,unused-parameter,unused-alias,unused-with,unused-rec"
                "--fix"
                "--unsafe-fixes"
              ];
              includes = [ "*.nix" ];
            };
            nixfmt = {
              command = "nixfmt";
              includes = [ "*.nix" ];
            };
            ruff-check = {
              command = "ruff";
              options = [
                "check"
                "--fix"
              ];
              includes = [ "*.py" ];
            };
            ruff-format = {
              command = "ruff";
              options = [ "format" ];
              includes = [ "*.py" ];
              priority = 1;
            };
            shfmt = {
              command = "shfmt";
              options = [
                "-s"
                "-w"
                "-i"
                "2"
              ];
              includes = [
                "*.sh"
                "*.envrc"
              ];
            };
            stylua = {
              command = "stylua";
              includes = [ "*.lua" ];
            };
            typstyle = {
              command = "typstyle";
              includes = [ "*.typ" ];
            };
          };
        };
      };
    };
}
