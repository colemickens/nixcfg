#!/usr/bin/env nu

def "main deploy" [ host: string ] {
  let toplevel = (^nix eval --raw $".#nixosConfigurations.($host).config.system.build.toplevel")
  let dl_cmd = (^printf "'%s' " ...[$"sudo" "nix" "build" "--no-link" "--accept-flake-config" "--option" "narinfo-cache-negative-ttl" "0" $"--profile" "/nix/var/nix/profiles/system" $toplevel ])
  let switch_cmd = (^printf "'%s' " ...[ "sudo" $"($toplevel)/bin/switch-to-configuration" "switch" ])
  let cmd = $"($dl_cmd) && ($switch_cmd)"
  ^ssh $"cole@($host)" -- $cmd

  header "light_green_reverse" $"deploy\(($host)\): done"
  print -e $"(char nl)"
}

def "main selfup" [verb: string] {
  let toplevel = (nix build --no-link --accept-flake-config $".#toplevels.(^hostname | str trim)" --print-out-paths)
  sudo nix build --no-link --profile "/nix/var/nix/profiles/system" $toplevel
  sudo $"($toplevel)/bin/switch-to-configuration" $verb
}

def "main darwinup" [] {
  sudo darwin-rebuild switch --option narinfo-cache-negative-ttl 0 --flake /Users/cole/code/nixcfg
}

def main [] {
  print -e "run a command!"
}
