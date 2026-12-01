<img src="assets/icon.svg" width="64" height="64" alt="">

# nixos-config

Configuración declarativa de NixOS (`nixos-unstable`) con flakes: Plasma 6 + Konveyor (tiling),
kernel CachyOS (LTO, x86-64-v3), Home Manager + plasma-manager, Steam con Proton-CachyOS.

## Estructura

```text
flake.nix                 mkHost: cada salida = hostname = carpeta en hosts/
modules/                  módulos de sistema compartidos (cada host elige cuáles importa)
  base.nix                  arranque, idioma, nix, audio, usuario marco, Home Manager
  cachyos.nix               kernel CachyOS + caché binaria lantian + ananicy-cpp
  plasma.nix                Plasma 6 + plasma-login-manager + Konveyor
  gaming.nix                Steam + proton-cachyos + MangoHud
  nvidia.nix                driver NVIDIA (módulos abiertos)
  ssh.nix                   OpenSSH solo con clave
home/                     Home Manager de marco (igual en todas las máquinas)
dotfiles/                 colores, Konsole, Konveyor, fondo
hosts/
  nixos-vm/                 VM de pruebas (sudo sin contraseña, contraseña inicial, llave de la VM)
  desktop/                  PC: i5-13400F + RTX 4060
    disko.nix                 particionado (DESTRUCTIVO al instalar)
    hardware-configuration.nix
scripts/vm/               herramientas para la VM de pruebas (no se usan en el PC)
```

Para aplicar cambios en una máquina ya instalada:

```sh
sudo nixos-rebuild switch --flake ~/nixos-config
```

> Los flakes dentro de un repo git **solo ven archivos registrados en git**. Si creas un archivo
> nuevo, haz `git add` antes de reconstruir (o fallará con "path does not exist").

## Instalación en el PC (`desktop`)

Disco destino: **Crucial BX500 240 GB SATA** →
`/dev/disk/by-id/ata-CT240BX500SSD1_1911E178BDA5`. Se borra entero.
**No se tocan** `nvme0n1` (Kingston, Bazzite), `nvme1n1` (Crucial P3, Extra) ni `sda` (WD, Almacen);
Extra y Almacen se montan después en `/mnt/Extra` y `/mnt/Almacen` sin formatearlos.

### 0. Antes de empezar

1. Graba la ISO minimal en un USB (`nixos-minimal-unstable-x86_64-linux.iso`).
2. BIOS (ASUS, tecla `Supr` al encender) → **Boot → Secure Boot → OS Type: Other OS**
   (desactiva Secure Boot; la ISO y systemd-boot no están firmados. Bazzite sigue arrancando igual).

### 1. Arrancar la ISO y abrir SSH (en el PC)

Enciende el PC, pulsa `F8` (menú de arranque ASUS) y elige el USB (entrada UEFI). En la consola:

```sh
sudo loadkeys es                # teclado español
nmtui                           # "Activate a connection" → tu Wi-Fi → contraseña
passwd                          # contraseña temporal para el usuario "nixos" de la ISO
ip -4 addr                      # anota la IP (p. ej. 192.168.1.50)
```

### 2. Desde el laptop

```sh
ssh nixos@192.168.1.50
sudo -i
```

### 3. Comprobar el disco (no seguir si no coincide)

```sh
lsblk -o NAME,SIZE,MODEL,SERIAL
ls -l /dev/disk/by-id/ata-CT240BX500SSD1_1911E178BDA5   # debe apuntar al SSD de 240 GB
```

### 4. Clonar el repo, particionar y montar

```sh
git clone https://github.com/marcopq/nixos-config /root/nixos-config
cd /root/nixos-config

# Borra SOLO el disco de disko.nix, crea EFI + btrfs (@, @home, @nix, @log) y lo monta en /mnt.
# Pregunta antes de borrar y muestra el disco: debe ser ...CT240BX500SSD1_1911E178BDA5 → responde "y".
nix --experimental-features 'nix-command flakes' run github:nix-community/disko/latest -- \
  --mode destroy,format,mount --flake .#desktop

lsblk -o NAME,SIZE,MODEL,MOUNTPOINTS   # solo el SSD de 240 GB debe tener cosas en /mnt
```

### 5. Revisar el hardware detectado

El archivo del repo se escribió a partir de lo visto en Bazzite; se sustituye por lo que detecta la ISO
(los sistemas de archivos los pone `disko`, por eso `--no-filesystems`):

```sh
nixos-generate-config --no-filesystems --root /mnt --show-hardware-config \
  > hosts/desktop/hardware-configuration.nix
git diff --stat      # ver si cambió algo (súbelo al repo después desde NixOS)
```

### 6. Instalar

La caché lantian evita compilar el kernel CachyOS (horas). La ISO no la conoce, así que se pasa a mano:

```sh
nixos-install --flake .#desktop --no-root-passwd \
  --option extra-substituters 'https://cache.lantian.pub/lantian' \
  --option extra-trusted-public-keys 'lantian:WVGO7vsRMSEN+h7Lp7kv6SAmrkEXgUGbbXm7jMDjBuQ='

# Si se corta con "Killed" (falta de RAM al compilar el módulo NVIDIA con clang),
# repite el mismo comando añadiendo: --max-jobs 1 --cores 4   (lo ya bajado se conserva)

nixos-enter --root /mnt -c 'passwd marco'     # tu contraseña (sudo y login)

# Dejar el repo en tu home y la Wi-Fi configurada
cp -a /root/nixos-config /mnt/home/marco/nixos-config
chown -R 1000:100 /mnt/home/marco/nixos-config
cp /etc/NetworkManager/system-connections/*.nmconnection /mnt/etc/NetworkManager/system-connections/
chmod 600 /mnt/etc/NetworkManager/system-connections/*.nmconnection
```

### 7. Primer arranque

```sh
reboot
```

Quita el USB, pulsa `F8` y elige el SSD **CT240BX500SSD1** (el PC sigue arrancando Bazzite por
defecto: NixOS no cambia el orden de arranque mientras `canTouchEfiVariables = false`).
Desde el laptop ya puedes entrar con `ssh marco@<ip>` (solo con tu clave).

Cuando NixOS pase a ser el sistema principal: poner `canTouchEfiVariables = true` en
`hosts/desktop/default.nix`, cambiar el `device` de `disko.nix` al disco definitivo y reinstalar.

### 8. Post-installation

#### GitHub CLI (`gh`) and `git push`

Home Manager installs `gh` and configures it as git's credential helper for github.com, so
`git push` works once you are logged in. Do this **in Konsole inside the Plasma session**, not
over SSH: only there can `gh` reach KWallet and store the token encrypted. Over SSH it falls back
to plain text in `~/.config/gh/hosts.yml`.

```sh
gh auth login      # GitHub.com → HTTPS → Login with a web browser (open the URL, enter the code)
gh auth status     # must say: Logged in to github.com account <user> (keyring)
cd ~/nixos-config && git push
```

If KWallet asks to create a wallet, use the same password as your user account so it unlocks
automatically at login. No `gh auth setup-git` is needed: Home Manager already set up the
credential helper.

## VM de pruebas

- `scripts/vm/create-vm.sh` — crea la VM `nixos-test` (`ssh nixos-vm`).
- `scripts/vm/deploy.sh` — copia el repo a la VM y aplica `#nixos-vm`.
- `scripts/vm/create-install-test.sh` — VM desechable que ensaya esta guía con discos que imitan
  los del PC (mismo `by-id`).
- `scripts/vm/{snapshot,screenshot,type,run-in-session}.sh` — utilidades.
