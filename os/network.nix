# Networking: NetworkManager and the firewall. Remote access (SSH) is a module of its own.
{ ... }:

{
  networking.networkmanager.enable = true;
  networking.firewall.enable = true;
}
