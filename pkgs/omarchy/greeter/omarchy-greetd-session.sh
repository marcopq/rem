#!@bash@/bin/bash
# The desktop session the login screen starts (greeter.qml hands it to greetd, which needs an
# absolute path): Hyprland under UWSM, as NixOS's hyprland-uwsm.desktop runs it. Takes the place
# of upstream's default/splash/login-session.
exec @uwsm@/bin/uwsm start hyprland-uwsm.desktop
