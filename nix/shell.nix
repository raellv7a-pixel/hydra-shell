{
  quickshell,
  nixfmt,
  statix,
  deadnix,
  shfmt,
  shellcheck,
  jsonfmt,
  lefthook,
  kdePackages,
  mkShell,
  python3,
  cmake,
  ninja,
  pkg-config,
  qt6,
  wayland,
  pipewire,
}:
mkShell {
  #it's faster than mkDerivation / mkShell
  packages = [
    quickshell
    (python3.withPackages (pp: [ (pp.callPackage ./materialyoucolor.nix { }) ]))

    # native modules (Native/Input, Native/Spectrum, Palette)
    cmake
    ninja
    pkg-config
    wayland
    pipewire
    qt6.qtbase
    qt6.qtdeclarative

    # nix
    nixfmt # formatter
    statix # linter
    deadnix # linter

    # shell
    shfmt # formatter
    shellcheck # linter

    # json
    jsonfmt # formatter

    # CoC
    lefthook # githooks
    kdePackages.qtdeclarative # qmlfmt, qmllint, qmlls and etc; Qt6
  ];
}
