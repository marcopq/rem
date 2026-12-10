# Networking: NetworkManager and the firewall. Remote access (SSH) is a module of its own.
{ lib, ... }:

{
  networking.networkmanager.enable = lib.mkDefault true;
  networking.firewall.enable = true;
}
