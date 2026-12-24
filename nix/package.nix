{
  version ? "dirty",
  extraPackages ? [ ],
  runtimeDeps ? [
    brightnessctl
    cliphist
    ddcutil
    wlsunset
    wl-clipboard
    wlr-randr
    imagemagick
    wget
    (python3.withPackages (pp: [ materialyoucolor ] ++ lib.optional calendarSupport pp.pygobject3))
  ],

  lib,
  stdenv,
  # build
  cmake,
  ninja,
  pkg-config,
  patchelf,
  qt6,
  quickshell,
  pipewire,
  wayland,
  # runtime deps
  brightnessctl,
  cliphist,
  ddcutil,
  wlsunset,
  wl-clipboard,
  wlr-randr,
  imagemagick,
  wget,
  # GTK3 theme so @define-color overrides from the theming templates actually
  # apply — plain GTK3 apps (no libadwaita) fall back to a non-themeable
  # embedded Adwaita stub without it. Exposed via XDG_DATA_DIRS, not PATH:
  # it ships no binary, only share/themes/adw-gtk3{,-dark}.
  adw-gtk3,
  python3,
  materialyoucolor ? python3.pkgs.callPackage ./materialyoucolor.nix { },
  wayland-scanner,
  # calendar support
  calendarSupport ? false,
  evolution-data-server,
  libical,
  glib,
  libsoup_3,
  json-glib,
  gobject-introspection,
}:
let
  src = lib.cleanSourceWith {
    src = ../.;
    filter =
      path: type:
      !(builtins.any (prefix: lib.path.hasPrefix (../. + prefix) (/. + path)) [
        /.github
        /.gitignore
        /Assets/Screenshots
        /Scripts/dev
        /nix
        /Native/build
        /Native/Input
        /LICENSE
        /README.md
        /flake.nix
        /flake.lock
        /shell.nix
        /lefthook.yml
        /CLAUDE.md
        /CREDITS.md
      ]);
  };

  giTypelibPath = lib.makeSearchPath "lib/girepository-1.0" [
    evolution-data-server
    libical
    glib.out
    libsoup_3
    json-glib
    gobject-introspection
  ];
in
stdenv.mkDerivation {
  pname = "hydra-shell";
  inherit version src;

  dontUseCmakeConfigure = true;

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
    patchelf
    qt6.wrapQtAppsHook
  ];

  buildInputs = [
    qt6.qtbase
    qt6.qtdeclarative
    qt6.qtmultimedia
    pipewire
    wayland
  ];

  buildPhase = ''
    runHook preBuild
    cmake -S Native -B "$TMPDIR/native-build" -GNinja -DCMAKE_BUILD_TYPE=Release
    cmake --build "$TMPDIR/native-build"
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/hydra-shell" "$out/bin"
    cp -r --no-preserve=mode . "$out/share/hydra-shell"
    mkdir -p "$out/share/hydra-shell/Native/build"
    install -m755 "$TMPDIR/native-build/libhydrapalette.so" \
      "$out/share/hydra-shell/Native/build/libhydrapalette.so"

    # CMake writes descriptors with the source/build directory as the plugin
    # path. Repoint them at the store tree and make each module self-contained.
    for module in Input Spectrum; do
      module_dir="$out/share/hydra-shell/Native/$module"
      qmldir="$module_dir/qmldir"
      test -f "$qmldir" || {
        echo "missing generated QML module descriptor: $qmldir" >&2
        exit 1
      }
      sed -i -E "s#^(plugin[[:space:]]+[^[:space:]]+)[[:space:]]+[^[:space:]]+#\1 $module_dir#" "$qmldir"
      plugin_name="$(awk '$1 == "plugin" { print $2; exit }' "$qmldir")"
      test -n "$plugin_name" || {
        echo "missing plugin descriptor in $qmldir" >&2
        exit 1
      }
      module_plugin="$module_dir/lib$plugin_name.so"
      module_lib="lib''${plugin_name%plugin}.so"
      install -m755 "$TMPDIR/native-build/$module_lib" "$module_dir/$module_lib"
      patchelf --add-rpath "$module_dir" "$module_plugin"
    done

    ln -s ${quickshell}/bin/qs "$out/bin/hydra-shell"
    runHook postInstall
  '';

  preFixup = ''
    qtWrapperArgs+=(
      --prefix PATH : ${lib.makeBinPath ([ quickshell ] ++ runtimeDeps ++ extraPackages)}
      --prefix XDG_DATA_DIRS : ${wayland-scanner}/share
      --prefix XDG_DATA_DIRS : ${adw-gtk3}/share
      --set-default QS_CONFIG_PATH "$out/share/hydra-shell"
      ${lib.optionalString calendarSupport "--prefix GI_TYPELIB_PATH : ${giTypelibPath}"}
    )
  '';

  meta = {
    description = "A sleek and minimal desktop shell thoughtfully crafted for Wayland, built with Quickshell.";
    homepage = "https://github.com/raellv7a-pixel/hydra-shell";
    license = lib.licenses.mit;
    mainProgram = "hydra-shell";
  };
}
