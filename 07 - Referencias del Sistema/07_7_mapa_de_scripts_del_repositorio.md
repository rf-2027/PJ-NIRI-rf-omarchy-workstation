---
title: "Mapa de Scripts del Repositorio (Radiografía de scripts/)"
tags:
  - capa-07-referencias
  - scripts
  - inventario
  - automatizacion
  - arquitectura
aliases:
  - Mapa de Scripts del Repositorio
  - 07.7 Mapa de Scripts
  - 07_7 Mapa de Scripts del Repositorio
  - Radiografía de scripts
date: 2026-12-01
---

# 🗺️ Mapa de Scripts del Repositorio (`scripts/`)

> [!NOTE]
> **Navegación de Capa:**
> * Anterior: [[07.6 - Estandar de Duo Repositorios y Arbol de Decision (git-setup vs shared_dir)]]
> * Subir al Hub: [[07.0 - Referencias del Sistema (MOC)|📑 Hub de Capa 07]]
> * Índice Maestro: [[00_0_mapa_general_del_sistema|🏠 Inicio (MOC)]]
> * Catálogo CLI relacionado: [[07.5 - Catalogo y Manual de Herramientas CLI del Playbook]]

Acá tenés la radiografía completa y al día de todo lo que vive regado bajo `scripts/` en este repositorio: el árbol real por carpeta, cómo se conectan los scripts con el `Makefile`, `systemd`, `udev` y los hooks de PAM, qué llama a qué y cada flag, subcomando o variable de entorno verificada directo contra el código fuente.

> [!IMPORTANT]
> **Alcance de esta nota:**
> Este documento retrata estrictamente el estado actual del árbol `scripts/` (43 scripts ejecutables/librerías principales más pruebas auxiliares embebidas), sus puntos de entrada reales y los solapamientos o desfases visibles hoy en el código.

---

## 🌳 Árbol Completo de `scripts/`

```text
scripts/
├── README.md                                 (41 lín.)  Resumen operativo del directorio
├── validate_vault.py                         (133 lín.) Validador de frontmatter, wikilinks y fences del vault
│
├── omarchy-onboarding/                       Bootstrap de máquinas (PADRE/HIJA), convergencia y regeneración de usuarios
│   ├── README.md                             (49 lín.)
│   ├── onboard-machine.sh                    (1207 lín.) Onboarding en 4 etapas (sudoers, pacman, forkhub, rol)
│   ├── converge-workstation.sh               (1366 lín.) Convergencia idempotente de capas 01 a 07 (zero-/etc/skel vía helper, `--only-user`)
│   ├── lib-user-provisioning.sh              (532 lín.)  Helper compartido (`source`): `useradd -M` sin `/etc/skel` y wipe seguro preservando UID/GID
│   ├── regen-user.sh                         (213 lín.)  Regeneración explícita (`make regen-user` / `make regen-test-users`)
│   ├── install-clavis.sh                     (880 lín.)  Instalador modular de Clavis Shell + Niri (`niri`, zero-/etc/skel y `--wipe` vía helper)
│   ├── install-alexsh.sh                     (794 lín.)  Instalador integral e idempotente del perfil `alexsh` (`quickshell-dots`, `--wipe` vía helper)
│   ├── pkgbuilds/omarchy-hyprland-titlebars-git/PKGBUILD PKGBUILD parcheado para `hyprland-git`
│   └── ci-idempotencia.sh                    (150 lín.)  Suite de idempotencia e inocuidad (--dry-run)
│
├── forkhub/                                  Gestión declarativa de flota de forks y repos bare
│   ├── forkhub                               (1335 lín.) CLI principal de auditoría, sync upstream y update local
│   ├── repos.d/                              (20 archivos .conf: 11 clavis, 3 neovim, 2 nyxuri, 2 tools, 1 desktop, 1 omarchy)
│   └── systemd/
│       ├── forkhub.service                   (9 lín.)   Ejecuta /usr/local/bin/forkhub update --all
│       └── forkhub.timer                     (10 lín.)  Diario 04:30 con RandomizedDelaySec=1800
│
├── synchub/                                  Suite declarativa de sincronización (/z-drive -> Btrfs + Google Drive)
│   ├── synchub                               (527 lín.)  CLI declarativa con retención GFS en Btrfs
│   ├── targets.d/                            (4 .conf: boveda, idalia, tries, uploads-gracie)
│   └── systemd/
│       ├── synchub@.service                  (10 lín.)  Instancia parametrizada: /usr/local/bin/synchub sync %i
│       └── synchub@.timer                    (12 lín.)  OnBootSec=5min, OnUnitActiveSec=30min
│
├── secrets/                                  Cifrado/descifrado seguro de secretos del sistema (age) y sync GPG CI
│   ├── lib-frase.sh                          (266 lín.)  Librería compartida (source) para manejo seguro de passphrase
│   ├── desbloquear-secretos.sh               (335 lín.)  Descifra en /dev/shm y aprovisiona SSH, rclone, gh, git y GPG
│   ├── cifrar-secretos.sh                    (50 lín.)   Empaqueta y cifra staging en secrets.tar.gz.age
│   ├── recifrar-interactivo.sh               (65 lín.)   Asistente interactivo de recifrado con limpieza opcional del staging
│   ├── probar-descifrado.sh                  (76 lín.)   Valida contraseña e integridad de secrets.tar.gz.age en RAM
│   ├── sync-arch-package-secrets.sh          (100 lín.)  Copia secrets GPG entre repos *-arch vía workflow efímero en GitHub Actions
│   └── secrets.tar.gz.age                    (paquete cifrado con age)
│
└── guest-sandbox/                            Sesión amnésica volátil en RAM (tmpfs 8G)
    └── guest-session-manager.sh              (124 lín.)  Monta tmpfs + /etc/amnesic-skel en login y destruye en logout
```

---

## 🔗 Diagrama de Relaciones (`Makefile`, `systemd`, PAM y Llamadas entre Scripts)

### 1. Puertas de Entrada del Sistema (`Makefile`, `systemd`, `udev` y PAM)

```mermaid
flowchart LR
    subgraph MAKE["Makefile raíz (make/*.mk)"]
        M_INST["install / install-padre / install-hija / install-clavis / install-clavis-fast / install-alexsh"]
        M_CONV["converge / audit"]
        M_REGEN["regen-user / regen-test-users"]
        M_IDEM["test-idempotence"]
        M_SEC["secrets / lock-secrets / test-secrets"]
        M_FORK["forks / forks-sync / forks-audit"]
        M_SYNC["sync / sync-replica / sync-status"]
        M_SAND["sandbox-status / sandbox-reset"]
        M_QUAL["vault-validate / lint"]
    end

    subgraph SYS["systemd, udev y PAM (assets/system/)"]
        PAM["PAM /etc/pam.d/system-login\n(pam_exec.so open/close_session)"]
        U1500["user@1500.service.d/cleanup.conf\n(ExecStopPost)"]
        U1501["user@1501.service.d/rollback.conf\n(ExecStopPost)"]
        S_BOOT["sandbox-btrfs-boot-reset.service"]
        S_FORK["forkhub.timer -> forkhub.service"]
        S_SHUB["synchub@.timer -> synchub@.service"]
        S_UDEV["99-almacen-btrfs.rules ->\nsynchub-btrfs-attach.service"]
        S_STACK["sync-{tries,vaughan,idalia,uploads-gracie}.timer\n+ sync-tries-watcher.service"]
        S_PERMS["{z,zt,z-drive,z-home-repos,\nandroid-sdk,android-projects}-perms.{service,timer}"]
    end

    subgraph CORE["Scripts principales en scripts/"]
        ONB["omarchy-onboarding/onboard-machine.sh"]
        CONV["omarchy-onboarding/converge-workstation.sh"]
        ALEX["omarchy-onboarding/install-alexsh.sh"]
        REGEN["omarchy-onboarding/regen-user.sh"]
        CI["omarchy-onboarding/ci-idempotencia.sh"]
        VAL["validate_vault.py"]
        DESB["secrets/desbloquear-secretos.sh"]
        CIF["secrets/cifrar-secretos.sh"]
        PROB["secrets/probar-descifrado.sh"]
        FK["forkhub/forkhub"]
        SHUB["synchub/synchub"]
        SALL["sync-stack/sync-all"]
        SSTAT["sync-stack/sync-status"]
        SIND["sync-stack/sync-{tries,vaughan,idalia,uploads-gracie}\n+ sync-tries-watcher"]
        GUEST["guest-sandbox/guest-session-manager.sh"]
    end

    M_INST --> ONB
    M_INST -->|"install-alexsh"| ALEX
    M_CONV --> CONV
    M_REGEN --> REGEN
    M_IDEM --> CI
    M_SEC --> DESB
    M_SEC --> CIF
    M_SEC --> PROB
    M_FORK -->|"forks / forks-sync*"| FK
    M_SYNC --> SALL
    M_SYNC --> SSTAT
    M_QUAL --> VAL

    PAM --> GUEST
    U1500 --> GUEST
    S_FORK --> FK
    S_SHUB --> SHUB
    S_UDEV --> SHUB
    S_STACK --> SIND
```

> [!WARNING]
> **Desfases visibles hoy en `make/forks.mk`:**
> * `make forks-audit` intenta ejecutar `./scripts/forkhub/auditar-forks.sh`, pero ese archivo ya no existe en `scripts/forkhub/` (la auditoría contra upstream vive ahora en `forkhub upstream`).
> * `make forks-sync` llama a `forkhub sync`, pero el enrutador de `scripts/forkhub/forkhub` no reconoce `sync`: sus subcomandos reales son `sync-upstream` (forks contra upstream) y `update` (clones locales).

### 2. Llamadas Internas y `source` entre Scripts

```mermaid
flowchart TD
    subgraph ONBOARD["omarchy-onboarding/"]
        UPLIB["lib-user-provisioning.sh"]
        CI2["ci-idempotencia.sh"] -->|"--dry-run --padre / --hija"| ONB2["onboard-machine.sh"]
        ONB2 -->|"--full"| CONV2["converge-workstation.sh"]
        CONV2 -->|"source"| UPLIB
        CONV2 -->|"Capa 4.7 --embedded"| ALEX2["install-alexsh.sh"]
        ALEX2 -->|"source"| UPLIB
        REGEN2["regen-user.sh"] -->|"source"| UPLIB
        REGEN2 -->|"USER=alexsh"| ALEX2
        REGEN2 -->|"otros / --test-users"| CONV2
    end

    subgraph SECRETS["secrets/"]
        LIB["lib-frase.sh"]
        DESB2["desbloquear-secretos.sh"] -->|"source"| LIB
        CIF2["cifrar-secretos.sh"] -->|"source"| LIB
        RECIF2["recifrar-interactivo.sh"] -->|"source"| LIB
    end

    ONB2 -->|"sin gh auth"| DESB2
    ONB2 -->|"upstream / sync-upstream --all"| FK2["forkhub/forkhub"]
    CONV2 -->|"Capa 01 secretos"| DESB2
```

---

## ⚠️ Solapamientos Visibles Hoy

Al revisar el código línea por línea saltan a la vista estos solapamientos activos dentro de `scripts/`:

| Par / Grupo solapado | Qué comparte hoy | Diferencia práctica real |
| :--- | :--- | :--- |
| **`scripts/secrets/cifrar-secretos.sh`** vs. **`scripts/secrets/recifrar-interactivo.sh`** | Ambos hacen `source lib-frase.sh` y ejecutan `cifrar_paquete_seguro`. | `cifrar-secretos.sh` es el envoltorio directo que invoca `make lock-secrets`; `recifrar-interactivo.sh` añade pantalla limpia, listado previo del staging y pregunta final para borrar el directorio temporal. |

---

## 📋 Fichas Completas por Dominio

> [!TIP]
> El conteo de líneas indicado en cada ficha corresponde al código real actual del repositorio (`wc -l`). Todos los subcomandos, flags y variables de entorno provienen directamente de los `case`, `getopts` y expansiones `${VAR:-...}` de cada archivo.

### 1. Raíz de `scripts/`

#### `scripts/validate_vault.py` (~133 líneas)
- **Qué hace:** Escanea todos los `.md` del vault (excluyendo `.git/`, `.obsidian/` y `scripts/`). Valida que cada nota (salvo `README.md` y `AGENTS.md`) tenga frontmatter YAML con `title`, `tags`, `aliases` y `date`, que los bloques de código cercados estén balanceados y que cada wikilink `[[...]]` (incluyendo los escapados con `\|` dentro de tablas) resuelva a una nota o recurso real en `assets/`.
- **Quién lo invoca:** `make vault-validate` (`make/quality.mk`) o ejecución manual (`python3 scripts/validate_vault.py`).
- **A quién llama:** Ningún otro script; solo librería estándar de Python (`os`, `re`, `sys`).
- **Flags / subcomandos / env vars:** Ninguno. Toma la raíz del vault relativa a `__file__` (`..`). Sale con código `0` si hay 0 errores críticos (las advertencias de frontmatter no fallan el comando) y `1` si hay errores.

---

### 2. `scripts/omarchy-onboarding/`

#### `scripts/omarchy-onboarding/onboard-machine.sh` (~1207 líneas)
- **Qué hace:** Asistente de incorporación de una máquina Arch/Omarchy en 4 etapas:
  - **Etapa 0 (Pre-Flight):** Normaliza reglas `%wheel` en `/etc/sudoers.d/00-omarchy-wheel`, crea `04_<user>` y `zz_04_<user>` con `NOPASSWD`, sincroniza `/etc/forkhub/repos.d/*.conf` y audita/sincroniza forks contra upstream si hay `gh` autenticado.
  - **Etapa 1:** Instala `acl` y `git`, asegura `$ZROOT` (`2770 root:wheel` + ACLs), agrega y firma la clave GPG de `[omarchy-personal]` (retirando la vieja), crea `/etc/pacman.d/omarchy-personal.conf`, el flag `omarchy-personal-dev.flag` (solo PADRE) y el hook `pre-refresh-pacman.d/10-omarchy-personal`, converge `pacman.conf` y corre `pacman -Sy`.
  - **Etapa 2 (bifurcación por rol):** En **PADRE** clona `/z/pj-omarchy`, inicializa con `./pj listo` (o parsea `proyecto.yml` / `clone-repos.sh`), reconcilia permisos/ACLs/`safe.directory`, crea symlinks `/z/fo-omarchy` y `/z/fork-docs` y activa Modo Live con `omarchy dev link --no-reboot`. En **HIJA** corre `omarchy update`, `omarchy provision user --force`, `omarchy reinstall pkgs` y `omarchy refresh herdr`.
  - **Etapa 3:** Verifica paquetes `omarchy*`, repo `[omarchy-personal]` y `omarchy dev status`. Si se pasó `--full`, encadena `converge-workstation.sh`.
- **Quién lo invoca:** `make install`, `make install-padre` (`--padre --full`), `make install-hija` (`--hija --full`), `make install-clavis` (`--padre --full --only-user niri`), `ci-idempotencia.sh`, symlink `/usr/local/bin/omarchy-onboard` o manual.
- **A quién llama:** `scripts/forkhub/forkhub` (`upstream`, `sync-upstream --all`), `scripts/secrets/desbloquear-secretos.sh` (si falta `gh auth` en terminal interactiva), `scripts/omarchy-onboarding/converge-workstation.sh` (con `--full`, propagando `--only-user`) y `$WORKSPACE_DIR/pj listo` o `clone-repos.sh`.
- **Flags y opciones:**
  - `--padre`, `--dev`: selecciona rol PADRE (si no se pasa rol, pregunta interactivamente `1` o `2`).
  - `--hija`, `--client`, `--hijas`: selecciona rol HIJA.
  - `--users "<u1 u2...>"`: usuarios adicionales a validar/aprovisionar.
  - `--only-user <user>`: con `--full`, converge todas las capas (01–07) con paridad 100 % creando y aprovisionando un único perfil de escritorio (ej. `niri`).
  - `--skip-fork-sync`: omite la auditoría y sincronización previa de forks.
  - `--full`: al terminar el onboarding ejecuta `converge-workstation.sh` (heredando `--dry-run` si aplica).
  - `-n`, `--dry-run`: simula sin modificar el sistema ni requerir `root`.
  - `-h`, `--help`: muestra ayuda.
- **Variables de entorno:** `ZROOT` (default `/z`), `OMARCHY_WORKSPACE_DIR` (default `$ZROOT/pj-omarchy`), `DEV_DIR` (default `$ZROOT/fo-omarchy`), `PACMAN_CONF` (`/etc/pacman.conf`), `PACMAN_D` (`/etc/pacman.d`), `SUDOERS_D` (`/etc/sudoers.d`), `FORKHUB_CONF_DIR` (`/etc/forkhub/repos.d`), `SKIP_FORK_SYNC` (`false`), `SUDO_USER`, `TMPDIR`.

#### `scripts/omarchy-onboarding/converge-workstation.sh` (~1417 líneas)
- **Qué hace:** Converge de forma idempotente y no-destructiva las capas 01 a 07 completas de la workstation leyendo espejos de `assets/system/` y paquetes de `/z/rf-dotfiles/.chezmoidata/packages.json`: sudoers + `zz_04_<admin>`, secretos `age`, fix `i915.conf` + `mkinitcpio -P`, `/etc/skel` intacto, provisión unificada sin `/etc/skel` (`up_create_user_no_skel`) para los 10 perfiles estándar (`niri`, `niri-classic`, `niri-upstream`, `niri-test`, `nyxuri`, `nyxuri-upstream`, `nyxuri-upstream`, `omarchy-test`, `hyde`, `alexsh`) y amnésicos (`guest`, `sandbox`), SDDM tema Rice, directorios `/z*` y `/opt/android-sdk`, clones `/z/rf-dotfiles` y `/z/wallpaper-collection`, watchers de permisos, `synchub` + `sync-stack` + `rclone`, paquetes oficiales/personales/AUR + SDK Android, compilación de `niri-edge`/`key-cli`/`quickshell` (Clavis, Classic, Upstream)/`clavis-fish-theme`/`my_zsh_prompt`, MacTahoe, Nyxuri (Edge + Stable), delegación de `alexsh` a `install-alexsh.sh --embedded`, `chezmoi apply` (incluyendo `nyxuri-upstream`), wrappers Neovim, `forkhub`, symlink `omarchy-onboard` y habilitación de timers `systemd`.
- **Quién lo invoca:** `make converge`, `make audit` (`--dry-run`), `onboard-machine.sh --full`, `regen-user.sh` (re-aprovisionamiento post-wipe) o manual con `sudo`.
- **A quién llama:** Hace `source` de `scripts/omarchy-onboarding/lib-user-provisioning.sh`; invoca `scripts/omarchy-onboarding/install-alexsh.sh` (`--embedded`), `scripts/secrets/desbloquear-secretos.sh` (si `--unlock-secrets` o faltan `/etc/rclone/rclone.conf` o `~/.ssh/id_ed25519`, fuera de `--dry-run`) y utilidades del sistema (`pacman`, `yay`, `chezmoi`, `cargo`, `cmake`, `systemctl`, `udevadm`, etc.).
- **Flags y opciones:**
  - `-n`, `--dry-run`: audita cambios previstos sin escribir ni requerir `root`.
  - `--skip-builds`: salta compilaciones pesadas de `niri-edge`, `key-cli` y las tres variantes de `quickshell`.
  - `--unlock-secrets`, `--secrets`: fuerza el desbloqueo del bundle `secrets.tar.gz.age`.
  - `--non-interactive`, `--batch`, `-y`: ejecución desatendida sin prompts de contraseñas (usa el hash del admin como respaldo).
  - `--only-user <user>`: converge todas las capas (01–07) con paridad 100 % pero creando y aprovisionando únicamente el usuario indicado (omite otros perfiles, amnésicos y builds de variantes no usadas).
  - `-h`, `--help`: muestra ayuda.
- **Variables de entorno:** `BUILD_DIR` (default `/opt/src`), `OMARCHY_PATH` (default `/z/fo-omarchy`), `SUDO_USER`, `USER`, `TMPDIR`.

#### `scripts/omarchy-onboarding/lib-user-provisioning.sh` (~532 líneas — librería `source`)
- **Qué hace:** Fuente única de verdad ([[docs/adr/0004-provision-zero-skel-regeneracion-uid-y-shell-unico|ADR 0004]]) para provisión sin `/etc/skel` y regeneración segura preservando UID/GID:
  - `up_create_user_no_skel`: crea cuentas nuevas con `useradd -M` + `install -d -m 0700 -o <u> -g <u> /home/<u>` (idempotente; soporta `--uid`, `--shell`, `--groups`, `--home`, `--dry-run`).
  - `up_ensure_empty_home`: crea un directorio personal vacío `0700` sin `/etc/skel`.
  - `up_is_protected_user` / `up_resolve_admin_user`: bloquea incondicionalmente `root`, UID `0` y la cuenta administradora invocadora (`<admin>`).
  - `up_has_active_interactive_session`: consulta `loginctl list-sessions` ignorando sesiones `manager` / `manager-early` de `systemd linger`.
  - `up_stop_user_manager_and_wait`: detiene `user@<uid>.service` y espera de forma acotada (`pgrep -u <uid>`) hasta confirmar 0 procesos vivos.
  - `up_wipe_and_recreate_home`: orquesta el flujo seguro completo (bloqueo `root`/`<admin>` → 0 sesiones activas → `[s/N]` en persistentes con bypass `FORCE=1`/`--force` → parada ordenada + 0 procesos → `rm -rf` + `install -d -m 0700 -o <uid> -g <gid>` sin invocar jamás `userdel`; soporta `--dry-run`).
  - `UP_DISPOSABLE_USERS`: lista canónica del lote desechable (`niri-test`, `niri-upstream`, `nyxuri`, `nyxuri-upstream`, `nyxuri-upstream`, `omarchy-test`).
- **Quién la carga (`source`):** `converge-workstation.sh`, `install-clavis.sh`, `install-alexsh.sh`, `regen-user.sh` y la suite automatizada `tests/omarchy-onboarding/test-user-provisioning.sh`.
- **Variables de entorno:** `UP_HOME_ROOT` (default `/home`), `UP_ADMIN_USER`, `UP_STOP_TIMEOUT` (default `15`), `UP_POLL_INTERVAL` (default `0.2`), `FORCE`, `SUDO_USER`, `INVOKING_USER`.

#### `scripts/omarchy-onboarding/regen-user.sh` (~213 líneas)
- **Qué hace:** Punto de entrada explícito para regenerar desde cero el `$HOME` de una cuenta existente (o del lote desechable completo) usando `lib-user-provisioning.sh`, preservando estrictamente la cuenta y su UID/GID y re-aprovisionando de forma canónica (`alexsh` → `install-alexsh.sh`; cualquier otro perfil o lote `--test-users` → `converge-workstation.sh --non-interactive` una sola vez al final). En modo `--test-users` realiza un preflight atómico de sesiones activas sobre los 6 perfiles desechables antes de tocar ningún directorio.
- **Quién lo invoca:** `make regen-user USER=<u> [FORCE=1] [DRY_RUN=1]`, `make regen-test-users [DRY_RUN=1]` (`make/install.mk`) o manual con `sudo`.
- **A quién llama:** Hace `source` de `lib-user-provisioning.sh`; invoca `install-alexsh.sh` (para `alexsh`) o `converge-workstation.sh` (para el resto y `--test-users`).
- **Flags y opciones:** `--test-users`, `-f`/`--force` (equivalente a `FORCE=1`), `-n`/`--dry-run`, `--skip-builds`, `-h`/`--help`, `<usuario>`.
- **Variables de entorno:** `FORCE`, `INVOKING_USER`, `UP_CONVERGE_SCRIPT`, `UP_ALEXSH_SCRIPT`, `UP_ALLOW_NON_ROOT` (costuras de prueba).

#### `scripts/omarchy-onboarding/install-clavis.sh`
- **Qué hace:** Instala y converge de forma idempotente el entorno gráfico de **Clavis Shell + Niri Edge** enfocado en el usuario `niri` (o `--user <nombre>`): usuario sin `/etc/skel` vía `up_create_user_no_skel`, wipe explícito opcional `--wipe` vía `up_wipe_and_recreate_home`, paquetes repo y AUR sin conflictos (`quickshell`/`quickshell-git`, `mpvpaper`), `/z/rf-dotfiles` y `/z/wallpaper-collection`, compilación e instalación de `niri-edge`, `key-cli`, Clavis Shell (`/usr`), `clavis-fish-theme`, `prompt`, tema MacTahoe + defaults de sistema, `chezmoi apply` (salvo `--skip-chezmoi`), paleta Matugen, `clavis/outputs.kdl`, `gsettings`, servicios de usuario Clavis, `niri-update.timer`, SDDM y definiciones `forkhub` de Clavis.
- **Quién lo invoca:** `make install-clavis-fast` (`make/install.mk`), `converge-workstation.sh` (Capa 4.1–4.4 con `--embedded --skip-chezmoi`, usado tanto por `make install` como por `make install-clavis`) o manual con `sudo`.
- **A quién llama:** Hace `source` de `lib-user-provisioning.sh`.
- **Flags y opciones:** `-n`/`--dry-run`, `--skip-builds`, `--skip-chezmoi`, `--wipe`, `-f`/`--force` (bypass `[s/N]` en `--wipe`, equivalente a `FORCE=1`), `--user <nombre>`, `--embedded`, `-h`/`--help`.

#### `scripts/omarchy-onboarding/install-alexsh.sh` (~794 líneas)
- **Qué hace:** Instala y converge de forma idempotente el perfil aislado `alexsh` (`robert-flo/quickshell-dots`, rama `personal`): creación de cuenta sin `/etc/skel` vía `up_create_user_no_skel`, wipe explícito opcional `--wipe` vía `up_wipe_and_recreate_home`, paquetes repo/AUR sin conflictos, migración en 2 etapas a `hyprland-git` + `hyprlock-git` + `omarchy-hyprland-titlebars-git`, compilación de `cursorshape.so`, 13 symlinks + `hardware.lua` con `TZ`, iconos `Suru++-Asprómauros`, releases `v1.0`, Codex/Claude (`mise` + `extras/ai-config/install.sh`), helper VPN (`vpn-update.timer`), SDDM Rice canónico y `forkhub`. Sin `--wipe` es 100 % no-destructivo.
- **Quién lo invoca:** `make install-alexsh` (`make/install.mk`), `converge-workstation.sh` (Capa 4.7 con `--embedded`), `regen-user.sh` (para `USER=alexsh`) o manual con `sudo`.
- **A quién llama:** Hace `source` de `lib-user-provisioning.sh`.
- **Flags y opciones:** `-n`/`--dry-run`, `--skip-builds`, `--wipe`, `-f`/`--force` (bypass `[s/N]` en `--wipe`, equivalente a `FORCE=1`), `--embedded`, `-h`/`--help`.
#### `scripts/omarchy-onboarding/ci-idempotencia.sh` (~150 líneas)
- **Qué hace:** Valida idempotencia e inocuidad de `onboard-machine.sh --dry-run`. Si corre como `root` (ej. contenedor Arch de CI), instala dependencias mínimas, crea el usuario `ci` y se re-ejecuta como `ci`. Corre dos veces `--dry-run --padre` y dos veces `--dry-run --hija` en un sandbox temporal, compara salidas normalizadas con `diff -u` y comprueba que el sandbox, `/etc/pacman.conf` y `git config --system` queden intactos.
- **Quién lo invoca:** `make test-idempotence` (`make/install.mk`), CI o manual.
- **A quién llama:** `scripts/omarchy-onboarding/onboard-machine.sh`.
- **Flags / subcomandos / env vars:** Sin flags CLI. Respeta `RUNNER_TEMP` y `TMPDIR`; exporta `ZROOT` y `OMARCHY_WORKSPACE_DIR` apuntando al sandbox aislado.

---

### 3. `scripts/forkhub/`

#### `scripts/forkhub/forkhub` (~1335 líneas)
- **Qué hace:** CLI declarativa para toda la flota de repositorios y forks (20 archivos `.conf` en `repos.d/` o `/etc/forkhub/repos.d/`): consulta el estado local (`status`), audita toda la topología de clones en disco buscando árboles sucios, commits sin push o repos en `/zt` (`audit`), supervisa/poda/sincroniza repos bare en `/z-home-repos/.bare` (`bare`), compara forks contra sus upstreams vía GitHub API (`upstream`), sincroniza forks respetando las estrategias `adr0024`, `rebase-branch`, `ff-only`, `adr013` o congelados `manual`/`frozen`/`none` (`sync-upstream`), actualiza clones locales protegiendo árboles sucios y creando refs de respaldo `refs/forkhub/backup/...` (`update`), y registra/retira definiciones `.conf` (`add`/`remove`).
- **Quién lo invoca:** `make forks` (`forkhub status`), `make forks-sync` (nota: llama `forkhub sync`, subcomando inexistente hoy), `forkhub.timer` → `forkhub.service` (`/usr/local/bin/forkhub update --all` diario a las 04:30), `onboard-machine.sh` (`upstream` y `sync-upstream --all`), o manual.
- **A quién llama:** Ejecuta `eval "$post_update"` si está definido en el `.conf` de cada repo tras actualizarlo; usa `git`, `gh`, `python3` y `notify-send`.
- **Subcomandos y flags:**
  - `status [--upstream|-u]`: dashboard local (o delega a `upstream`).
  - `audit [-d|--dirty-only]`: recorre `/z-home-repos`, `/z-home-repos/repos`, `/z/vaults`, `/z/pj-omarchy`, `/z/rf-dotfiles`, `/z/nvims`, `/z/wallpaper-collection`, `/z-drive/tries`, `/opt/src`, `/zt`, y al final incluye `bare audit --inline`.
  - `bare [audit|status|prune|sync|fetch]`: `audit` acepta `-d|--dirty-only` y `--inline`; `sync` acepta `-n|--dry-run`.
  - `upstream` / `check-upstream [target] [-g|--group <g>] [-a|--all]`: auditoría vía `gh api`.
  - `sync-upstream [fork|-a|--all] [-n|--dry-run] [-g|--group <g>]`: sincroniza forks en un directorio temporal según `sync_strategy`.
  - `update [repo|-a|--all] [-n|--dry-run] [-g|--group <g>] [-f|--force]`: actualiza clones locales (`-f` incluye repos con `auto_update=false`).
  - `add <nombre> <ruta_dir> [branch] [remote] [group]`: genera `<nombre>.conf`.
  - `remove` / `rm <nombre> [-f|--force]`: borra el `.conf` sin tocar el repo en disco.
  - `list` / `repos` / `targets`: lista las definiciones cargadas.
  - `-h`, `--help`, `help`: ayuda general o por subcomando.
- **Variables de entorno:** `FORKHUB_CONF_DIR` (prioridad sobre `/etc/forkhub/repos.d` y `${SCRIPT_DIR}/repos.d`), `RAVN_HOME_REPOS_ROOT` (para resolver `.bare` y `repos` en `bare`), `TMPDIR`, `WAYLAND_DISPLAY` / `DISPLAY`.

---

### 4. `scripts/synchub/`

#### `scripts/synchub/synchub` (~527 líneas)
- **Qué hace:** CLI declarativa para sincronizar objetivos definidos en `/etc/synchub/targets.d/*.conf` (`boveda`, `idalia`, `tries`, `uploads-gracie`) hacia el disco externo `ALMACEN_BTRFS` (con `rsync`, snapshots Btrfs read-only y poda GFS: 12 horarios, 7 diarios, 4 semanales, 3 mensuales) y hacia Google Drive con `rclone`. Incluye escudo de carpeta vacía, bloqueo por objetivo (`flock` en `/z-drive/.sync-state/<target>.lock`) y supervisor de apagado `--poweroff`.
- **Quién lo invoca:** `synchub@.timer` → `synchub@.service` (`/usr/local/bin/synchub sync %i` cada 30 min), regla `udev` `99-almacen-btrfs.rules` → `synchub-btrfs-attach.service` (`/usr/local/bin/synchub sync tries --local-only` al montar `ALMACEN_BTRFS`), o manual.
- **A quién llama:** `sync-status` (desde `synchub status`, si está en `PATH`), `rsync`, `rclone`, `btrfs`, `python3` (cálculo GFS), `systemctl` y `notify-send`.
- **Subcomandos y flags:**
  - `status`, `--status` (también es el subcomando por defecto si se corre sin argumentos).
  - `sync [target|--all|all]` (o pasando directamente el `<target>` como primer argumento): acepta `-n|--dry-run`, `-c|--copy`, `-l|--local-only`, `-r|--cloud-only`, `--pull`, `--force-delete`, `--poweroff|--shutdown`.
  - `add <nombre>`: crea `/z-drive/<nombre>` (`2770 root:wheel` + ACL), despliega symlinks en `/home/*` y `/etc/skel`, escribe el `.conf` y habilita `synchub@<nombre>.timer`.
  - `remove` / `rm <nombre>`: deshabilita el timer/servicio, retira symlinks y borra el `.conf` (conserva datos).
  - `prune-snapshots` / `prune [prefijo]`: ejecuta poda GFS sobre `.snapshots` en `ALMACEN_BTRFS` (prefijo por defecto `tries`).
  - `targets` / `list`: lista los `.conf` existentes.
  - `-h`, `--help`, `help`.
- **Variables de entorno:** No lee overrides externos para rutas (`CONF_DIR`, `STATE_DIR` y `EXCLUDE_FILE` son constantes); solo inspecciona `WAYLAND_DISPLAY` / `DISPLAY` para notificaciones.

---


### 6. `scripts/secrets/`

#### `scripts/secrets/lib-frase.sh` (~266 líneas — librería `source`)
- **Qué hace:** Centraliza el manejo seguro de la contraseña maestra de `age` para los scripts de secretos: nunca deja que `age -p` autogenere contraseñas, pasa la frase por pipe (`AGE_PASSPHRASE_FD=3` con `age-plugin-batchpass` o fallback vía pseudo-terminal `python3` `pty`), valida que la frase nueva coincida con la del paquete actual (salvo rotación explícita), impide perder archivos accidentalmente al recifrar (`comm -23`), verifica el archivo cifrado descifrándolo de vuelta, guarda respaldo en `~/.cache/ravn-piloto/secrets-backups` y hace `mv` atómico. Instala un `trap EXIT` común para limpiar temporales registrados con `lf_registrar`.
- **Quién lo invoca:** Cargada con `source` por `desbloquear-secretos.sh`, `cifrar-secretos.sh` y `recifrar-interactivo.sh`.
- **A quién llama:** `age`, `age-plugin-batchpass` (opcional), `python3`, `tar`.
- **Variables de entorno soportadas:**
  - `AGE_PASSPHRASE`: frase maestra no interactiva (vacía = error).
  - `AGE_PASSPHRASE_ACTUAL`: frase actual cuando se rota contraseña sin terminal.
  - `RECIFRAR_NUEVA_CLAVE=1`: autoriza rotación deliberada de contraseña.
  - `RECIFRAR_PERMITIR_PERDIDA=1`: permite que el nuevo paquete tenga menos entradas que el actual.
  - `LF_SIN_BATCHPASS=1`: fuerza el camino de respaldo con `python3 pty`.
  - `XDG_CACHE_HOME`: base para `ravn-piloto/secrets-backups`.

#### `scripts/secrets/desbloquear-secretos.sh` (~335 líneas)
- **Qué hace:** Descifra `secrets.tar.gz.age` en RAM (`/dev/shm`), aprovisiona `/etc/rclone/rclone.conf` + variables globales (`20-rclone.{conf,sh}`, `rclone.fish`), reparte `.ssh` (con `allowed_signers`), `~/.config/gh/`, `~/.config/git/` (generando `config` con firma SSH) y enlace de rclone a `/home/*` y `/etc/skel`, restaura `.gnupg`, `keyrings`, `ticktick-cli` y `.grokbot` en el usuario admin y corre smoke tests (`rclone listremotes`, `gh auth status`, `git config`). Con `--export-staging` extrae todo a un directorio para editarlo y salir sin tocar el sistema.
- **Quién lo invoca:** `make secrets` (`make/secrets.mk`), `onboard-machine.sh` (si falta `gh auth`), `converge-workstation.sh` (Capa 01) o manual.
- **A quién llama:** `source lib-frase.sh`, `age`, `tar`, `pacman` (si falta `age`), `rclone`, `gh`, `git`.
- **Flags / argumentos:**
  - `--export-staging [DIR]`: exporta el contenido descifrado a `DIR` (default `/tmp/staging-secrets`) para mantenimiento.
  - `[ARCHIVO_AGE]`: ruta opcional al paquete cifrado (default `scripts/secrets/secrets.tar.gz.age`).
  - `-h`, `--help`.
- **Variables de entorno:** `AGE_PASSPHRASE` (vía `lib-frase.sh`), `SUDO_USER`, `USER`.

#### `scripts/secrets/cifrar-secretos.sh` (~50 líneas)
- **Qué hace:** Empaqueta y cifra un directorio de staging en `secrets.tar.gz.age` delegando en `cifrar_paquete_seguro` de `lib-frase.sh` y asegurando permisos `600` sobre el archivo resultante.
- **Quién lo invoca:** `make lock-secrets` (`make/secrets.mk`) o manual.
- **A quién llama:** `source lib-frase.sh` (`cifrar_paquete_seguro`), `pacman` (si falta `age`).
- **Argumentos / env vars:** `[DIRECTORIO_SECRETOS]` (default `/tmp/staging-secrets`), `[SALIDA_AGE]` (default `scripts/secrets/secrets.tar.gz.age`). Hereda todas las env vars de `lib-frase.sh`.

#### `scripts/secrets/recifrar-interactivo.sh` (~65 líneas)
- **Qué hace:** Envoltorio interactivo de `cifrar_paquete_seguro`: lista los archivos detectados en el directorio de staging antes de cifrar y, al terminar con éxito, ofrece eliminar el directorio temporal de staging.
- **Quién lo invoca:** Manual (recomendado al final de `desbloquear-secretos.sh --export-staging`).
- **A quién llama:** `source lib-frase.sh` (`cifrar_paquete_seguro`).
- **Argumentos / env vars:** `[DIRECTORIO_SECRETOS]` (default `/tmp/staging-secrets`), `[SALIDA_AGE]` (default `scripts/secrets/secrets.tar.gz.age`). Env var propia: `RECIFRAR_BORRAR_STAGING` (`s`/`y` o `n`, default `n` sin terminal), más todas las de `lib-frase.sh`.

#### `scripts/secrets/probar-descifrado.sh` (~76 líneas)
- **Qué hace:** Verifica de forma interactiva y 100% en RAM (`/dev/shm`) que la contraseña maestra descifra `secrets.tar.gz.age`, que el `.tar.gz` es íntegro y lista si están presentes los 7 componentes clave (`rclone/rclone.conf`, `.ssh/id_ed25519`, `git/config`, `gh/hosts.yml`, `.gnupg`, `ticktick-cli`, `keyrings`) sin tocar el sistema.
- **Quién lo invoca:** `make test-secrets` (`make/secrets.mk`) o manual.
- **A quién llama:** `age -d`, `tar -tzf`.
- **Argumentos / env vars:** `[ARCHIVO_AGE]` (default `scripts/secrets/secrets.tar.gz.age`). Sin flags ni variables de entorno.

#### `scripts/secrets/sync-arch-package-secrets.sh` (~100 líneas)
- **Qué hace:** Sincroniza los secretos `GPG_PRIVATE_KEY` y `GPG_PASSPHRASE` de GitHub Actions desde `robert-flo/ravn-trio-arch` hacia un repositorio destino (default `robert-flo/ravn-git-bare-clone-arch`) publicando una rama efímera con un workflow temporal que los lee en Actions y los carga con `gh secret set`; al terminar (en `trap EXIT`) borra la rama remota y el clon temporal.
- **Quién lo invoca:** Manual.
- **A quién llama:** `gh` (`auth token`, `api`, `run list`, `run watch`, `secret list`), `git`.
- **Argumentos / env vars:** `[TARGET_REPO]` (default `robert-flo/ravn-git-bare-clone-arch`). Sin flags ni env vars propias (usa la sesión activa de `gh`).

---

### 8. `scripts/guest-sandbox/`

#### `scripts/guest-sandbox/guest-session-manager.sh` (~124 líneas)
- **Qué hace:** Administra el home amnésico en RAM de `guest` (`/home/guest`). Al abrir sesión monta un `tmpfs` de `8G` con `mode=700,nosuid,nodev` y copia la plantilla `/etc/amnesic-skel`; al cerrar sesión (cuando no quedan otras sesiones activas en `loginctl`) mata procesos de `guest`, desmonta el `tmpfs` (borrando todo de RAM) y limpia el punto de montaje.
- **Quién lo invoca:** PAM `/etc/pam.d/system-login` (`pam_exec.so seteuid`), drop-in `user@1500.service.d/cleanup.conf` (`ExecStopPost` con `stop`) o manual con `sudo`.
- **A quién llama:** `mount`, `umount`, `pkill`, `loginctl`.
- **Subcomandos / env vars:** En modo CLI acepta `start` / `mount`, `stop` / `umount`, `reset`, `status`. En modo PAM actúa según `PAM_USER` (solo `guest`) y `PAM_TYPE` (`open_session` / `close_session`). Log en `/var/log/guest-session.log`.

---

## 📊 Resumen Rápido de Puertas de Entrada (`Makefile` raíz)

| Target en `Makefile` | Módulo `make/*.mk` | Script / comando invocado |
| :--- | :--- | :--- |
| `make install` / `install-padre` | `make/install.mk` | `sudo ./scripts/omarchy-onboarding/onboard-machine.sh --padre --full` |
| `make install-hija` | `make/install.mk` | `sudo ./scripts/omarchy-onboarding/onboard-machine.sh --hija --full` |
| `make install-alexsh` | `make/install.mk` | `sudo ./scripts/omarchy-onboarding/install-alexsh.sh` |
| `make converge` | `make/install.mk` | `sudo ./scripts/omarchy-onboarding/converge-workstation.sh` |
| `make regen-user USER=<u>` | `make/install.mk` | `sudo FORCE=<f> ./scripts/omarchy-onboarding/regen-user.sh [--force] -- <u>` (`DRY_RUN=1` ejecuta `--dry-run` sin `sudo`) |
| `make regen-test-users` | `make/install.mk` | `sudo ./scripts/omarchy-onboarding/regen-user.sh --test-users` (`DRY_RUN=1` ejecuta `--dry-run` sin `sudo`) |
| `make audit` | `make/install.mk` | `sudo ./scripts/omarchy-onboarding/converge-workstation.sh --dry-run` |
| `make test-idempotence` | `make/install.mk` | `sudo ./scripts/omarchy-onboarding/ci-idempotencia.sh` |
| `make secrets` | `make/secrets.mk` | `./scripts/secrets/desbloquear-secretos.sh` |
| `make lock-secrets` | `make/secrets.mk` | `./scripts/secrets/cifrar-secretos.sh` |
| `make test-secrets` | `make/secrets.mk` | `./scripts/secrets/probar-descifrado.sh` |
| `make forks` | `make/forks.mk` | `forkhub status` |
| `make forks-audit` | `make/forks.mk` | `./scripts/forkhub/auditar-forks.sh` *(archivo ausente hoy)* |
| `make forks-sync` | `make/forks.mk` | `forkhub sync` *(subcomando inexistente hoy; usar `sync-upstream` o `update`)* |
| `make sync` | `make/sync.mk` | `sudo sync-all` |
| `make sync-replica` | `make/sync.mk` | `sudo sync-all --replica` |
| `make sync-status` | `make/sync.mk` | `sudo sync-status` |
| `make sandbox-status` / `sandbox-reset` | `make/sandbox.mk` | `sudo sandbox-btrfs-manager.sh status` / `reset` |
| `make vault-validate` | `make/quality.mk` | `python3 scripts/validate_vault.py` |
| `make lint` | `make/quality.mk` | `shellcheck -S error -x` sobre `scripts/**/*.sh` |
| `make test-forkhub` | `make/quality.mk` | `tests/forkhub/test-{update-divergence,nyxuri-hook}.sh` |
| `make doctor` | `make/doctor.mk` | 7 comprobaciones inline (sin invocar archivos de `scripts/`) |

> [!NOTE]
> Todos los targets del `Makefile` raíz (salvo `help`) respetan `DRY_RUN=1` (ej. `make converge DRY_RUN=1`) para previsualizar el comando sin ejecutarlo.
