# The template's machine with every part of rem a user may switch on, so CI builds them all before
# it publishes an update (gaming is on by default).
{
  imports = [ ../../../template/hosts/example ];

  rem.nvidia.enable = true;
  rem.agents.enable = true;
}
