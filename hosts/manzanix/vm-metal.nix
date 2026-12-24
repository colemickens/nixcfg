# QEMU for macos-run-as-vm.sh --metal and --venus: nixpkgs' QEMU, patched so
# that its own Cocoa window can show accelerated guest graphics on macOS.
#
# Guest GL goes through virglrenderer to ANGLE (GLES on Metal), as in
# vm-gl.nix. Guest Vulkan (venus) goes to virglrenderer's render server, which
# calls the Vulkan driver that VK_DRIVER_FILES names (kosmickrisp).
{ pkgs }:
let
  inherit (pkgs) fetchFromGitLab fetchurl;
  inherit (import ./vm-gl.nix { inherit pkgs; }) angle libepoxy;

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
  virglrenderer =
    (pkgs.virglrenderer.override {
      inherit libepoxy;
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
        # Only for the amdgpu renderer, which is Linux-only.
        patches = [ ];
        postPatch = (old.postPatch or "") + ''
          cp -r --no-preserve=mode ${venus-protocol} subprojects/venus-protocol-1.1.3
        '';
        nativeBuildInputs = [
          # venus-protocol generates its code with mako. This has to come
          # before nixpkgs' Python, which has only pyyaml.
          (pkgs.buildPackages.python3.withPackages (ps: [
            ps.mako
            ps.pyyaml
          ]))
          pkgs.git
        ]
        ++ old.nativeBuildInputs;
        # GL errors are fatal by default; ANGLE reports some harmless ones.
        mesonFlags = old.mesonFlags ++ [ "-Dcheck-gl-errors=false" ];
      });

  qemu =
    (pkgs.qemu.override {
      inherit libepoxy virglrenderer;
      # The blob alignment patch uses macOS 26's Hypervisor API.
      apple-sdk_15 = pkgs.apple-sdk_26;
      hostCpuTargets = [ "aarch64-softmmu" ];
      openGLSupport = true;
      virglSupport = true;
      rutabagaSupport = false;
      enableDocs = false;
      libgbm = null;
      libdrm = null;
    }).overrideAttrs
      (old: {
        patches = old.patches ++ [
          # -display cocoa,gl=es
          (qemuPatch "cocoa-gl" "sha256-lJx+Im18MFetJMEqZ0iDGPWCWzOK7NJOzJH96MUymo0=")
          # Mapping venus' memory into the guest under Hypervisor.framework.
          (qemuPatch "venus-blob-alignment" "sha256-SMByk7F8q/MpEjEUX7Lubc/7hBaCC/wRylxS7HtBt/c=")
          (qemuPatch "hvf-blob-subregion" "sha256-lN47qnEsl1QXJNbFhdooF8WAI0BusymqHJmsiNMoiqk=")
          # Without it the guest's desktop is limited to about 25 fps.
          (qemuPatch "display-pacing" "sha256-OKmw88tLECSOVd0Fio66yk96QH3w/usR/4T5PQ2mN/8=")
        ];
        # With gl=core, cocoa-gl leaves the window blank for two reasons:
        # - It draws the guest's screen to framebuffer 0, but macOS gives the
        #   window's layer its own. (With gl=es it is 0 anyway.)
        # - The layer isn't opaque, and the guest's unused alpha channel is 0,
        #   so macOS shows the window's background instead.
        postPatch = (old.postPatch or "") + ''
          substituteInPlace ui/cocoa.m \
            --replace-fail \
              'DisplayGLTexture texture = gl_scanout_borrow(gl_scanout_id);' \
              'GLint layer_fb;
                  glGetIntegerv(GL_FRAMEBUFFER_BINDING, &layer_fb);
                  DisplayGLTexture texture = gl_scanout_borrow(gl_scanout_id);' \
            --replace-fail \
              'glBindFramebuffer(GL_FRAMEBUFFER_EXT, 0);' \
              'glBindFramebuffer(GL_FRAMEBUFFER_EXT, layer_fb);' \
            --replace-fail \
              '[self setAsynchronous:NO];' \
              '[self setAsynchronous:NO];
                  [self setOpaque:YES];'
        '';
      });
in
{
  inherit angle virglrenderer qemu;
  # The Vulkan driver for --venus.
  kosmickrisp = pkgs.mesa;
}
