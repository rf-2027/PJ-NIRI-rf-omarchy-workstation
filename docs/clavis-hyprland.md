---
title: "hypr-upstream (Clavis Hyprland) — sabor de evaluación"
tags:
  - onboarding
  - clavis
  - hyprland
  - quickshell
aliases:
  - Clavis Hyprland
  - hypr-upstream
date: 2026-12-27
---

# hypr-upstream (Clavis Hyprland) — sabor de evaluación

Cuenta para correr la shell de **Clavis** sobre **Hyprland** con la rama
`codex/hyprland` de `StatIndet/quickshell`, sin Omarchy y sin los dotfiles
personales. Sirve para cherry-pickear lo que interese hacia el día a día en
niri sin ensuciar `niri` ni `niri-classic`.

## Parámetros

| Pieza | Valor |
|---|---|
| Usuario | `hypr-upstream` (persistente, en `PROTECTED_USERS`) |
| Rama de quickshell | `codex/hyprland` (upstream, solo lectura) |
| Árbol de fuentes | `/opt/src/quickshell-hyprland` (worktree de `/opt/src/quickshell`) |
| Prefijo de instalación | `/opt/clavis-hyprland` |
| Config de Clavis | `/opt/clavis-hyprland/etc/xdg/quickshell/clavis` |
| Perfil Chezmoi | `clavis-upstream` |
| Sesión Wayland | `Clavis (Hyprland)` → `/usr/local/bin/clavis-hyprland-session` |

## Cómo se instala

```bash
sudo /usr/local/bin/update-niri-desktop.sh          # compila §3.3
sudo scripts/omarchy-onboarding/converge-workstation.sh
sudo -u hypr-upstream -H chezmoi apply --source=/z/rf-dotfiles
```

`converge-workstation.sh` crea la cuenta (matriz `WORKSTATION_USERS`), instala
`/etc/sudoers.d/04_hypr-upstream` y `zz_04_hypr-upstream`, la sesión
(`/usr/share/wayland-sessions/clavis-hyprland.desktop`), el lanzador y las
unidades de usuario, y compila el prefijo en §4.3.3.

En `rf-dotfiles` el usuario hereda el perfil `clavis-upstream` y recibe
`.upstream/hypr/hyprland.lua` como única config de `~/.config/hypr` (sin
`~/.config/niri`, sin drop-ins de `clavis-shell.service` y con
`environment.d` apuntando a `/opt/clavis-hyprland`).

## Cómo se levanta la shell

1. `Hyprland --config ~/.config/hypr/hyprland.lua` arranca el compositor con
   `XDG_CONFIG_DIRS=/opt/clavis-hyprland/etc/xdg:/etc/xdg`.
2. `hyprland.lua` hace `dofile(.../scripts/hypr/session.lua)`, que en
   `hyprland.start` importa el entorno a systemd y arranca
   `clavis-hyprland.target`.
3. El target arrastra `clavis-hyprland-shell.service` (`key shell
   --foreground --no-duplicate` con el `XDG_CONFIG_DIRS` del prefijo) y
   `clavis-hyprland-clipboard.service` (`key clipboard watch`).

No se usa `clavis-shell.service` del paquete porque corre la shell de niri
desde `/etc/xdg/quickshell/clavis`; el nombre propio evita que `/etc/systemd/user`
pise al de niri para todos los usuarios. Tampoco se enlaza
`clavis-clipboard.service` de key-cli: esa unidad lleva `Requisite=niri.service`.

## Atajos de la sesión

`SUPER+Return` kitty, `SUPER+D` fuzzel, `SUPER+Space` lanzador de Clavis por
IPC (`qs -c clavis ipc call launcher toggle`), `SUPER+Q/F/V`,
`SUPER+Shift+E` sale, y `SUPER+1..9` / `SUPER+Shift+1..9` enfocan y mueven
ventanas de escritorio.

## Condición de retiro

Cuando la rama `codex/hyprland` llegue a `upstream/main` o cuando Clavis adopte
Hyprland como compositor principal, retirar este sabor y absorber lo que se
quiera conservar en el perfil de producción.
