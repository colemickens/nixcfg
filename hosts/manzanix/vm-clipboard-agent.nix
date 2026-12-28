# Clipboard sharing with the Mac in macos-run-as-vm.sh. spice-vdagent, the usual
# agent, uses GTK, which gets the clipboard on Wayland only while one of its
# windows has the focus, and it has none. This one uses the data-control
# protocol, as wl-copy does.
{
  fetchFromGitHub,
  rustPlatform,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "paprika-vdagent";
  version = "0.2.1-unstable-2026-11-09";
  src = fetchFromGitHub {
    owner = "thelicato";
    repo = "paprika-vdagent";
    rev = "9d9f8f27d74e24c89d29ea558922c477bd852278";
    hash = "sha256-F45QqR3rr4nnpLBBaIPobp55OfH6Djn0unuV3sbswiQ=";
  };
  cargoHash = "sha256-wCzljFZtDAz4c6lN0GzuiQyFnc8gO1P7BKjuhYP+4U4=";
  patches = [ ./patches/vm-paprika-vdagent-qemu.patch ];
  # The other tests need a compositor or an X server.
  cargoTestFlags = [ "--bins" ];
  meta.mainProgram = "paprika-vdagent";
})
