# The command line every host has: fish, git (with the GitHub CLI as credential helper) and the
# everyday tools.
{
  lib,
  pkgs,
  ...
}:

{
  programs.fish.enable = true;

  # git in /etc/gitconfig, with the GitHub CLI as credential helper (`gh auth login` once, then
  # `git push` works).
  programs.git = {
    enable = true;
    config = {
      # The empty helper drops any helper set before this one.
      credential = lib.genAttrs [ "https://github.com" "https://gist.github.com" ] (_: {
        helper = [
          ""
          "${lib.getExe pkgs.gh} auth git-credential"
        ];
      });
    };
  };

  environment.systemPackages = with pkgs; [
    gh
    vim
    curl
    wget
    ripgrep
    fd
    jq
    btop
  ];
}
