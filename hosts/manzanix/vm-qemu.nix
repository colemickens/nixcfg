# QEMU for macos-run-as-vm.sh --graphics=zink on this Mac: nixpkgs' QEMU, patched so
# that its own Cocoa window can show accelerated guest graphics on macOS.
#
# Guest Vulkan (venus) goes to virglrenderer's render server, which calls the
# driver that VK_DRIVER_FILES names (KosmicKrisp, from vm-mesa-host.nix). Guest
# OpenGL is Zink, so it arrives as Vulkan too. QEMU draws that guest's frames
# with Metal, straight from shared memory. Everything else in its window, such as
# the firmware's screen, is drawn with OpenGL ES from ANGLE (GLES on Metal).
#
# virgl, virglrenderer's OpenGL renderer, also runs on ANGLE. Zink bypasses it,
# but QEMU still needs it: it holds the plain 2D screens (firmware, GRUB, the
# LUKS prompt, the text console) as virgl textures. Guests without Zink can also
# use it for OpenGL.
{
  lib,
  angle,
  buildPackages,
  fetchFromGitLab,
  fetchurl,
  git,
  libepoxy,
  qemu,
  runCommand,
  virglrenderer,
}:
let
  # pkg-config files for ANGLE's EGL and GLES, which libepoxy and its users
  # look up as "egl" and "glesv2".
  angle-pc = runCommand "angle-pkg-config" { } ''
    mkdir -p "$out/lib/pkgconfig"
    cat > "$out/lib/pkgconfig/egl.pc" <<PC
    Name: egl
    Description: ANGLE EGL
    Version: 1.5
    Cflags: -I${angle}/include
    Libs: -L${angle}/lib -lEGL
    PC
    cat > "$out/lib/pkgconfig/glesv2.pc" <<PC
    Name: glesv2
    Description: ANGLE OpenGL ES
    Version: 3.0
    Cflags: -I${angle}/include
    Libs: -L${angle}/lib -lGLESv2
    PC
  '';

  # nixpkgs' libepoxy has no EGL on macOS.
  libepoxyAngle = libepoxy.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./patches/libepoxy-darwin-angle.patch ];
    # Load ANGLE by absolute path: nothing else provides EGL on macOS.
    postPatch = (old.postPatch or "") + ''
      substituteInPlace src/dispatch_common.c \
        --replace-fail '"libEGL.dylib"' '"${angle}/lib/libEGL.dylib"' \
        --replace-fail '"libGLESv1_CM.dylib"' '"${angle}/lib/libGLESv1_CM.dylib"' \
        --replace-fail '"libGLESv2.dylib"' '"${angle}/lib/libGLESv2.dylib"'
    '';
    mesonFlags = (lib.filter (f: !(lib.hasPrefix "-Degl=" f)) old.mesonFlags) ++ [ "-Degl=yes" ];
    propagatedBuildInputs = (old.propagatedBuildInputs or [ ]) ++ [ angle-pc ];
    # epoxy/egl.h includes ANGLE's EGL/eglplatform.h, so every user needs it.
    postFixup = (old.postFixup or "") + ''
      substituteInPlace "$dev/lib/pkgconfig/epoxy.pc" \
        --replace-fail 'Cflags: -I''${includedir}' 'Cflags: -I''${includedir} -I${angle}/include'
    '';
    # The tests need a GL context, which the build sandbox does not have.
    doCheck = false;
  });

  # The patches are for QEMU 11.1.4. They are not upstream; this project
  # maintains them on top of plain QEMU releases.
  qemuPatch =
    name: hash:
    fetchurl {
      url = "https://raw.githubusercontent.com/Benehiko/vee/56cbc88dfedbf313b86d4e3cf65306d42ee2b329/scripts/patches/qemu-11.1.4-${name}.patch";
      inherit hash;
    };

  # Must match virglrenderer's subprojects/venus-protocol.wrap.
  venus-protocol = fetchFromGitLab {
    domain = "gitlab.freedesktop.org";
    owner = "virgl";
    repo = "venus-protocol";
    tag = "v1.1.3";
    hash = "sha256-epSb26uLAbHYBDr+ju6rzFu4ozD/LUpRuou6hA/BFRM=";
  };

  # Venus works on macOS only after 1.3.0, the latest release.
  virglrendererVenus =
    (virglrenderer.override {
      libepoxy = libepoxyAngle;
      vulkanSupport = true;
    }).overrideAttrs
      (old: {
        version = "1.3.0-unstable-2026-12-22";
        src = fetchFromGitLab {
          domain = "gitlab.freedesktop.org";
          owner = "virgl";
          repo = "virglrenderer";
          rev = "0ac77b273e0ae134a215a870962a7685865c49c3";
          hash = "sha256-HEToO4y9mwkE32TXpnoFzflpqox0rf0FN9eOLGgFuV8=";
        };
        # nixpkgs' patches are only for the amdgpu renderer, which is Linux-only.
        patches = [
          ./patches/vm-virglrenderer-shm-sharing.patch
          # The guest's desktop freezing when its render server has died.
          ./patches/vm-virglrenderer-dead-server.patch
        ];
        postPatch = (old.postPatch or "") + ''
          cp -r --no-preserve=mode ${venus-protocol} subprojects/venus-protocol-1.1.3
        '';
        nativeBuildInputs = [
          # venus-protocol generates its code with mako. This has to come
          # before nixpkgs' Python, which has only pyyaml.
          (buildPackages.python3.withPackages (ps: [
            ps.mako
            ps.pyyaml
          ]))
          git
        ]
        ++ old.nativeBuildInputs;
        # GL errors are fatal by default; ANGLE reports some harmless ones.
        mesonFlags = old.mesonFlags ++ [ "-Dcheck-gl-errors=false" ];
      });
in
(qemu.override {
  libepoxy = libepoxyAngle;
  virglrenderer = virglrendererVenus;
  hostCpuTargets = [ "aarch64-softmmu" ];
  openGLSupport = true;
  virglSupport = true;
  # For -audiodev sdl. The window is still QEMU's own Cocoa one.
  sdlSupport = true;
  rutabagaSupport = false;
  enableDocs = false;
  libgbm = null;
  libdrm = null;
}).overrideAttrs
  (old: {
    patches = old.patches ++ [
      # The VM's disk is a flat VMDK, which QEMU reads and writes one request at
      # a time without this.
      ./patches/vm-qemu-vmdk-flat-parallel.patch
      # -display cocoa,gl=es
      (qemuPatch "cocoa-gl" "sha256-lJx+Im18MFetJMEqZ0iDGPWCWzOK7NJOzJH96MUymo0=")
      # Mapping venus' memory into the guest under Hypervisor.framework.
      ./patches/vm-qemu-hvf-blob-subregion.patch
      # Without it the guest's desktop is limited to about 25 fps.
      (qemuPatch "display-pacing" "sha256-OKmw88tLECSOVd0Fio66yk96QH3w/usR/4T5PQ2mN/8=")
      # QEMU crashing on a stray mouse or key event after the guest shuts down.
      ./patches/vm-qemu-cocoa-quit-crash.patch
      # Showing a guest compositor that renders with Vulkan or Zink.
      ./patches/vm-qemu-shm-scanout.patch
      # Drawing that memory with Metal instead of uploading it on the CPU.
      ./patches/vm-qemu-metal-scanout.patch
      # Resizing the window to any shape, which the guest then follows.
      ./patches/vm-qemu-window-shape.patch
      # Gestures on the Mac's trackpad, with -device virtio-touchpad-pci.
      ./patches/vm-qemu-touchpad.patch
      # Fullscreen that also covers the area beside the notch, and keys to get
      # out of it and to give the keyboard back to macOS.
      ./patches/vm-qemu-fullscreen.patch
      # Sound stopping for good after a stream is restarted at a bad moment.
      ./patches/vm-qemu-virtio-snd-release.patch
      # Giving the guest's free memory back to macOS, with -device
      # virtio-balloon-pci,free-page-reporting=on.
      ./patches/vm-qemu-hvf-discard-ram.patch
      # Running out of open files, which QEMU limits to 10240 on macOS.
      ./patches/vm-qemu-darwin-nofile.patch
      # The guest waiting forever for a fence that could not be created.
      ./patches/vm-qemu-virgl-fence-errors.patch
    ];
  })
