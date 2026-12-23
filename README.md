# Mac Setup (Personal Configuration)

Reproducible blueprint for configuring a Mac to my preferences. One folder per topic.

| Topic | Folder | What |
|---|---|---|
| macOS settings | [macos-settings/](macos-settings/macos-settings.md) | Finder, System Settings, mouse/trackpad, network drives, file manager, dock spacer, [shortcuts](macos-settings/keyboard-shortcuts.md) |
| Window management | [window-manager/](window-manager/window-manager.md) | yabai + skhd zones and launcher |
| Terminal | [terminal/](terminal/terminal.md) | fish, starship, atuin, xxh for portable remote shells. Install: `terminal/install.sh` |
| SSH | [ssh/](ssh/ssh.md) | ssh config, `ssh-why`, waking the sleeping homelab host. Install: `ssh/install.sh` |
| Homelab DNS | [homelab-dns/](homelab-dns/homelab-dns.md) | DNS auto-switcher for home LAN and VPN |
| USB-C docking station | [docking-station/](docking-station/docking-station.md) | dock guide, [ethernet NAC](docking-station/ethernet-nac.md), `net-diag.sh` |
| Virtualization | [virt-manager/](virt-manager/virt-manager.md) | virt-manager / libvirt / QEMU, launchable from Spotlight. Install: `virt-manager/install.sh` |
| Obsidian | [obsidian/](obsidian/obsidian.md) | CSS snippet for completed tasks |
| Software updates | [software-updates/](software-updates/software-updates.md) | `mac-outdated`: every outdated app, one install command. Install: `software-updates/install.sh` |
| Backdrop carousel | [backdrop-carousel/](backdrop-carousel/backdrop-carousel.md) | sync script for a Shortcut. Install: `backdrop-carousel/install.sh` |
| VPN | [vpn/](vpn/vpn.md) | `fastpi-vpn.sh`: WireGuard toggle for the "fastpi VPN" Shortcut. Install: `vpn/install.sh` |
| Git multi-account | [multiple-git-accounts/](multiple-git-accounts/multiple-git-accounts.md) | git identity per folder, signing, secret scan |
| After-update check | [after-update/](after-update/after-update.md) | `after-update`: every tool and setting, ✓/✗ after a macOS update. Install: `after-update/install.sh` |
| Tests | [tests/](tests/tests.md) | `tests/test-all.sh` runs every offline test and syntax check |
