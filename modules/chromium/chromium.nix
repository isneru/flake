{ ... }:
{
  flake.modules.homeManager.chromium = {
    programs.chromium = {
      enable = true;
      extensions = [ { id = "fcoeoabgfenejglbffodgkkbkcdhcgfn"; } ];
    };
  };
}
