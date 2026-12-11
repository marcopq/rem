# Your machines on top of rem. This repo holds only what is yours: user/ (you, on every machine),
# user/config/ (your own copies of the desktop's files, laid out like ~/.config) and hosts/ (one
# folder per machine). rem.lib.mkFlake builds them; rem's ARCHITECTURE.md says what goes where.
#
# Machines are the directories under hosts/: adding one is adding its folder and `git add`-ing it
# (a flake only sees tracked files). There is nothing to edit here.
{
  inputs.rem.url = "github:marcopq/rem";

  outputs = inputs: inputs.rem.lib.mkFlake { inherit inputs; };
}
