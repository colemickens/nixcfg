#!/usr/bin/env nu
# Pass this Mac's USB devices through to the VM that macos-run-as-vm.sh runs,
# while it is running. It talks to QEMU over the control socket that the script
# opens, with sudo: QEMU runs as root, so only root may use its socket.

const NC = "/usr/bin/nc"

def socket []: nothing -> string {
  let state = ($env.XDG_STATE_HOME? | default ($env.HOME | path join ".local/state"))
  $state | path join "manzanix-vm/qmp.sock"
}

# Run QMP commands in order, and return each one's reply.
def qmp [commands: list<record>]: nothing -> list<any> {
  let sock = (socket)
  if not ($sock | path exists) {
    error make --unspanned { msg: $"no VM control socket at ($sock); start the VM with macos-run-as-vm.sh" }
  }
  let requests = ($commands | enumerate | each {|c| $c.item | insert id $c.index })
  let input = ([{ execute: "qmp_capabilities" }] ++ $requests | each { to json --raw } | str join "\n") + "\n"
  let result = ($input | ^sudo $NC -U $sock | complete)
  # Events and the greeting have no id.
  let replies = ($result.stdout | lines | each { from json } | where { "id" in $in })
  if ($replies | length) != ($commands | length) {
    error make --unspanned { msg: $"no answer from the VM; is it running? ($result.stderr | str trim)" }
  }
  # Not in a closure: Nushell would add a confusing excerpt of this script.
  let errors = ($replies | where { "error" in $in })
  if ($errors | is-not-empty) {
    error make --unspanned { msg: $"QEMU: ($errors.0.error.desc)" }
  }
  $replies | sort-by id | get return
}

def parse-id [device: string]: nothing -> string {
  let id = ($device | str lowercase)
  if $id !~ '^[0-9a-f]{4}:[0-9a-f]{4}$' {
    error make --unspanned { msg: $"not a vendor:product ID such as 1234:5678: ($device)" }
  }
  $id
}

# The name QEMU knows a passed-through device by.
def qemu-id [id: string]: nothing -> string { $"usb-($id | str replace ':' '-')" }

def is-attached [id: string]: nothing -> bool {
  qmp [{ execute: "qom-get", arguments: { path: $"/machine/peripheral/(qemu-id $id)", property: "attached" } }] | first
}

def pick [prompt: string]: table -> string {
  let devices = $in
  if ($devices | is-empty) { error make --unspanned { msg: "no devices to choose from" } }
  let choice = ($devices | input list --display {|d| $"($d.id)  ($d.name)" } $prompt)
  if $choice == null { error make --unspanned { msg: "nothing chosen" } }
  $choice.id
}

# Show the Mac's USB devices, and which ones the VM has.
#
# status is "attached" if the VM has the device, "waiting" if the VM gets it
# once QEMU can open it, such as when it is plugged in, and "mac" otherwise.
def "main list" []: nothing -> table {
  let replies = (qmp [
    { execute: "human-monitor-command", arguments: { command-line: "info usbhost" } }
    { execute: "qom-list", arguments: { path: "/machine/peripheral" } }
  ])
  let on_mac = ($replies.0 | parse --regex 'USB device (?<id>[0-9a-f]{4}:[0-9a-f]{4})(?:, (?<name>[^\r\n]*))?')
  let passed = ($replies.1
    | where type == "child<usb-host>"
    | get name
    | parse --regex '^usb-(?<vendor>[0-9a-f]{4})-(?<product>[0-9a-f]{4})$'
    | each {|d| $"($d.vendor):($d.product)" })
  let unplugged = ($passed | where $it not-in $on_mac.id | each {|id| { id: $id, name: "(not plugged in)" } })
  $on_mac ++ $unplugged | each {|d|
    let status = if $d.id not-in $passed { "mac" } else if (is-attached $d.id) { "attached" } else { "waiting" }
    { id: $d.id, name: $d.name, status: $status }
  }
}

# Give a USB device to the VM. The Mac can't use it until it is detached.
#
# The VM also gets it again whenever it is plugged back in. Eject drives on the
# Mac first: diskutil unmountDisk /dev/diskN
def "main attach" [
  device?: string # vendor:product, such as 1234:5678; asks if left out
] {
  let id = if $device != null { parse-id $device } else {
    main list | where status == "mac" | pick "Attach to the VM:"
  }
  let parts = ($id | split row ":" | each { into int --radix 16 })
  qmp [{ execute: "device_add", arguments: {
    driver: "usb-host", id: (qemu-id $id), vendorid: $parts.0, productid: $parts.1
  } }]
  # QEMU reports success even if it could not open the device, and keeps trying.
  sleep 1sec
  if (is-attached $id) {
    print $"attached ($id)"
  } else {
    print --stderr $"($id) is not attached yet: it is not plugged in, or macOS won't let go of it. QEMU keeps trying until you detach it."
  }
}

# Give a USB device back to the Mac. Unmount drives in the VM first.
def "main detach" [
  device?: string # vendor:product, such as 1234:5678; asks if left out
] {
  let id = if $device != null { parse-id $device } else {
    main list | where status != "mac" | pick "Detach from the VM:"
  }
  qmp [{ execute: "device_del", arguments: { id: (qemu-id $id) } }]
  print $"detached ($id)"
}

# Pass this Mac's USB devices through to the running VM.
def main [] {
  help main
}
