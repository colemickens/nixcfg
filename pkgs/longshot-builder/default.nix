{
  lib,
  rustPlatform,
  fetchgit,
  makeWrapper,
  pkg-config,
  clang,
  lld,
  cargo,
  rustc,
  cmake,
  ninja,
  python3,
  git,
  glslang,
  shaderc,
  vulkan-headers,
  spirv-headers,
  vulkan-memory-allocator,
  vulkan-loader,
  ffmpeg,
  dav1d,
  SDL2,
}:

let
  rev = "8bd637aeeede289903018cc6b54e05fba4a98e57";
in
rustPlatform.buildRustPackage {
  pname = "longshot-builder";
  version = "0-unstable-2026-12-03";

  # Pinned to PR #2692 (native AArch64 Linux / Apple M5 / 16 KB pages / Borealis), see AGENTS-TODO.md
  src = fetchgit {
    url = "https://git.magicbean.dev/MagicBeanDev/Longshot.git";
    inherit rev;
    fetchSubmodules = false;
    hash = "sha256-hCeUKqC0PThpAwF9kfUnTypfx6rxmWC1cGy9MMWqJak=";
  };

  cargoHash = "sha256-23ptgv4tlpYYnHmPWES4ZG4QILDFR5OMySRN+KpWRDY=";

  # fs::copy keeps the Nix store's read-only mode, and cargo then cannot write
  # the copied Cargo.lock. Fixed in later versions of the PR.
  postPatch = ''
    substituteInPlace builder/crates/build-compile/src/rust_store.rs \
      --replace-fail 'fs::copy(f, &tmp).at(f)?;' 'fs::write(&tmp, fs::read(f).at(f)?).at(&tmp)?;'
  '';

  cargoBuildFlags = [
    "-p"
    "longshot-builder"
    "-p"
    "gen-shaders"
  ];

  # Tests expect the full developer environment and/or game dumps.
  doCheck = false;

  nativeBuildInputs = [
    makeWrapper
    pkg-config
    glslang
  ];

  buildInputs = [
    shaderc
  ];

  env = {
    SHADERC_LIB_DIR = "${shaderc.lib}/lib";
    LONGSHOT_GLSLANG = "${glslang}/bin/glslangValidator";
  };

  postInstall = ''
    mkdir -p $out/share/longshot
    # Cargo's target/ is several GB and the builder does not need it.
    tar --exclude=./target -cf - . | tar -xf - -C $out/share/longshot
    chmod -R u+w $out/share/longshot

    $out/bin/gen-shaders all \
      --glslang ${glslang}/bin/glslangValidator \
      --root $out/share/longshot
    rm -f $out/bin/gen-shaders

    wrapProgram $out/bin/longshot-builder \
      --run 'longshot_data="''${XDG_DATA_HOME:-$HOME/.local/share}/longshot"' \
      --run 'export LONGSHOT_BUILDS_DIR="''${LONGSHOT_BUILDS_DIR:-$longshot_data/builds}"' \
      --run 'export LONGSHOT_PROFILE_DIR="''${LONGSHOT_PROFILE_DIR:-$longshot_data/profile}"' \
      --set-default LONGSHOT_OWN_TOOLS 1 \
      --set-default LONGSHOT_ROOT "$out/share/longshot" \
      --set-default LONGSHOT_VULKAN_HEADERS "${vulkan-headers}" \
      --set-default LONGSHOT_SPIRV_HEADERS "${spirv-headers}" \
      --set-default LONGSHOT_VMA_HEADERS "${vulkan-memory-allocator}" \
      --set-default LONGSHOT_GLSLANG "${glslang}/bin/glslangValidator" \
      --set-default LONGSHOT_SDL2 "${SDL2}/lib" \
      --prefix PKG_CONFIG_PATH : "${
        lib.makeSearchPath "lib/pkgconfig" [
          ffmpeg.dev
          dav1d.dev
          SDL2.dev
        ]
      }" \
      --prefix LD_LIBRARY_PATH : "${
        lib.makeLibraryPath [
          shaderc.lib
          vulkan-loader
          SDL2
          ffmpeg.lib
        ]
      }" \
      --prefix PATH : "${
        lib.makeBinPath [
          clang
          lld
          cargo
          rustc
          pkg-config
          glslang
          # The game's Rust compiles shaderc itself: nixpkgs' static one lacks
          # glslang and SPIRV-Tools.
          cmake
          ninja
          python3
          git
        ]
      }"
  '';

  meta = {
    description = "Native static recompiler builder for Longshot (PR #2692 AArch64 Linux)";
    homepage = "https://longshot.magicbean.dev/";
    license = lib.licenses.gpl3Plus;
    platforms = [
      "aarch64-linux"
      "x86_64-linux"
    ];
    mainProgram = "longshot-builder";
  };
}
