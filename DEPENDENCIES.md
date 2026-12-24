# Hydra Shell - Dependências do Sistema

Lista de pacotes de sistema que a **Hydra Shell** (incluindo o **Screen Toolkit**)
realmente invoca em tempo de execução — auditada em `Services/`, `Modules/` e
`Scripts/` (toda chamada `Process { command: [...] }`, `exec_cmd(...)` e
`command -v` do repositório), não apenas copiada de um empacotamento anterior.

**Fonte de verdade para automação:** `Scripts/bash/install.sh`. Este arquivo é a
versão legível para humanos da mesma lista; se os dois divergirem, o script
está certo — abra uma issue.

O motor é o **Quickshell oficial** (`quickshell >= 0.3.2`, pacote `extra` do
Arch/CachyOS); os módulos nativos exibem áudio pelo PipeWire e são compilados
no checkout por `Scripts/dev/build-native.sh`.

## Arch Linux / CachyOS (`pacman`) — obrigatórios

```bash
sudo pacman -S --needed \
    quickshell kitty mesa xorg-xwayland noto-fonts noto-fonts-emoji ttf-dejavu \
    luciole gvfs gvfs-smb gvfs-mtp gvfs-afc gvfs-dnssd glib-networking \
    xdg-terminal-exec 7zip poppler bat ffmpegthumbnailer \
    gnome-keyring xdg-user-dirs xdg-utils papirus-icon-theme breeze-cursors \
    qt6-5compat qt6-imageformats qt6-multimedia-ffmpeg python-pillow python-pip python-setuptools python-wheel pybind11 \
    qt6-base qt6-declarative qt6-wayland qt6-shadertools qt6-multimedia qt6-svg qt6ct \
    umbriel \
    grim slurp hyprpicker wl-clipboard \
    tesseract tesseract-data-eng tesseract-data-por \
    imagemagick zbar curl ffmpeg jq gifski \
    python python-gobject \
    xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-umbriel \
    wf-recorder translate-shell adw-gtk-theme \
    brightnessctl ddcutil wlsunset cliphist wlr-randr wget playerctl \
    bluez bluez-utils networkmanager \
    pipewire pipewire-pulse pipewire-alsa wireplumber rtkit \
    polkit power-profiles-daemon udisks2 git \
    shelly shelly-flatpak-backend
```

### Módulos nativos (Input, Palette e Spectrum)

A Hydra compila módulos Qt/QML e bibliotecas nativas no próprio checkout.
O build exige `cmake`, `pkgconf`, `base-devel`, `qt6-base`, `qt6-declarative`,
`wayland`, `wayland-protocols` e `libpipewire` (headers `libpipewire-0.3`).
Execute
`bash Scripts/dev/build-native.sh` antes de iniciar um checkout manual; o
instalador e o preview chamam esse build.

- `Native/Input` (módulo `qs.Native.Input`): o Window Switcher consulta os
  modificadores reais pelo Qt após uma barreira Wayland.
- `Native/Spectrum` (módulo `qs.Native.Spectrum`): `HydraSpectrum` analisa a
  saída padrão e, quando solicitado, a entrada do microfone no PipeWire.
- `Native/Palette.cpp`: `libhydrapalette.so` acelera a quantização de paletas usada
  pelo Python (`Native/build/libhydrapalette.so`).

Os binários, `qmldir` e metadata em `Native/Input/`, `Native/Spectrum/` e
`Native/build/` são gerados localmente e não versionados. Os `qmldir` apontam
para o diretório absoluto do checkout: reconstrua após mover o checkout ou
trocar a versão do Qt. No Nix, o `installPhase` reconstrói esses módulos e
reaponta os `qmldir` para o diretório do pacote no store.

Qt 6.12 exporta `QtQuick.Color`; o singleton de cores da Hydra é
`qs.Commons.HydraColor`, evitando essa colisão sem alterar paletas ou tokens.

O instalador provisiona Umbriel e o login gráfico (SDDM e Xorg para a tela
de login; sessão Hydra em Wayland). `--tty` dispensa a ativação do SDDM.
Use `xdg-desktop-portal-umbriel` para compartilhamento de tela externo; não
instale o backend Hyprland para uma sessão Umbriel.

O monitor de desempenho usa o Python já obrigatório e `/proc`/sysfs para a
telemetria de sistema e AMD (`amdgpu`); não requer `rocm-smi`, `amd-smi` nem
privilégios de administrador. VRAM por processo depende do DRM fdinfo acessível
ao usuário. A coleta NVIDIA, quando habilitada explicitamente, usa o
`nvidia-smi` fornecido pelo driver; sensores não expostos permanecem indisponíveis.


## Arch Linux / CachyOS (`pacman`) — opcionais (funcionalidades específicas)

```bash
sudo pacman -S --needed \
    fastfetch evtest vulkan-tools waifu2x-ncnn-vulkan khal xorg-xcursorgen librsvg
```

## Motor Quickshell oficial (`quickshell`, binários `qs`/`quickshell`)

A Hydra roda sobre o **Quickshell oficial** (`outfoxxed/quickshell`) na versão
`>= 0.3.2`, distribuído pelo repositório `extra` do Arch/CachyOS com os
binários em `/usr/bin`. Não use fork, clone próprio nem links globais em
`/usr/local` ou `/usr/bin`; o pacote oficial já entrega `qs` e `quickshell`
no `PATH` de todos os contextos de sessão.

```bash
sudo pacman -S --needed quickshell
qs --version   # exige Quickshell >= 0.3.2
```

O instalador confere a compatibilidade com Qt. Se necessário, recompila a
versão oficial 0.3.2 com `cli11` e `vulkan-headers` e instala um lançador
privado em `~/.local/bin/qs`. Sob Nix, o pacote vem do `nixpkgs` (`pkgs.quickshell`) e o
`nix/package.nix` compila os módulos nativos separadamente contra o Qt 6 e o
PipeWire do próprio nixpkgs.

## Material 2025

O instalador usa o pacote compatível existente ou instala a distribuição
Python 3.0.4 verificada por SHA-256 na área do usuário. Não exige AUR.
O pacote Python é [`materialyoucolor`](https://pypi.org/project/materialyoucolor/)
`>=3.0.2,<4`; a geração histórica 2021 permanece interna à Hydra. O instalador
verifica essa dependência mesmo com `--skip-optional`. Nix fixa a versão 3.0.4
e o hash em `nix/materialyoucolor.nix`, disponível no pacote e no devShell.
Para desenvolvimento em um venv: `python -m pip install -r Scripts/python/requirements.txt`.
Não há instalação ou download no caminho de geração/preview.

Extras opcionais:

```bash
paru -S --needed wl-screenrec-git papirus-folders
# Só em máquinas com GPU NVIDIA:
paru -S --needed nvibrant-bin
```

## Serviços de sistema que precisam estar habilitados

```bash
sudo systemctl enable --now NetworkManager.service bluetooth.service power-profiles-daemon.service
```

Sem isso, `BluetoothService.qml`, `NetworkService.qml`/`VPNService.qml` e
`PowerProfileService.qml` degradam graciosamente (funcionalidade indisponível),
mas não é a experiência "shell cuida de tudo" que o projeto pretende entregar.

## Detalhes das dependências opcionais

- **papirus-folders** (AUR): necessário apenas para o modelo "Papirus Folders" (Modelos de Cores → categoria System). Ativar esse modelo dispara um pedido de permissão via polkit **uma única vez** (`Scripts/bash/papirus-folders-setup.sh`) para conceder `sudo` sem senha só para esse binário — depois disso, a cor das pastas do Papirus é atualizada automaticamente a cada troca de wallpaper/esquema, sem prompts. Sem o pacote instalado, o modelo falha silenciosamente ao ser ativado (toast de erro avisa).
- **xorg-xcursorgen** (+ **librsvg**, provê `rsvg-convert`): necessário apenas para o fallback Xcursor do modelo "Cursor" (Modelos de Cores → categoria System). Sem eles, a shell ainda gera e aplica o tema hyprcursor (vetorial, formato nativo do Hyprland) normalmente — apenas apps XWayland/toolkits que não falam hyprcursor não verão o cursor adaptativo até o fallback estar disponível.
- **evtest**: necessário apenas para "Mostrar teclas pressionadas" (Configurações → OSD → Geral). A captura fica desligada por padrão porque lê eventos brutos de `/dev/input/eventN`; selecione o dispositivo correto e conceda acesso por grupo `input` ou regra udev consciente do risco. Sem o binário ou sem permissão, a shell não inicia a captura e mostra um aviso.
