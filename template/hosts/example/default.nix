# One machine: what differs from rem and user/. The folder's name is the machine's hostname.
# Switch rem's parts on or off here (rem.<module>.enable), e.g.:
#   rem.nvidia.enable = true;
#   rem.gaming.enable = false;
{
  imports = [ ./hardware-configuration.nix ];

  # Set once at install time; never change it afterwards.
  system.stateVersion = "27.05";
}
