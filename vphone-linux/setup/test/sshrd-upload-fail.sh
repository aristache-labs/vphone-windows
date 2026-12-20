#!/usr/bin/env bash
# The SSH ramdisk wait in setup/create-vm.sh stops at once when sending the ramdisk failed
# (issue 56), and keeps waiting otherwise. The loop is cut out of create-vm.sh as it is and run
# against stand-ins for the ramdisk boot and for ssh-ramdisk.sh.
set -Eeuo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
temporary=$(mktemp -d)
trap 'rm -rf -- "$temporary"' EXIT
loop=$(sed -n '/local boot_pid=\$! bootlog=/,/^    done$/p' "$repo/setup/create-vm.sh")
[ -n "$loop" ] || { echo 'FAIL the wait loop was not found in create-vm.sh'; exit 1; }
failures=0
run() { # run <name> <boot stand-in body> <ssh answers after N tries, or never> -> prints the outcome
  local name=$1 boot=$2 answer=$3 dir=$temporary/$1
  mkdir -p "$dir/.runs-sshrd" "$dir/T"
  printf '#!/usr/bin/env bash\nn=$(cat %q 2>/dev/null || echo 0); n=$((n+1)); echo $n > %q\n[ %q != never ] && [ "$n" -ge %q ]\n' \
    "$dir/count" "$dir/count" "$answer" "${answer/never/0}" > "$dir/T/ssh-ramdisk.sh"
  chmod +x "$dir/T/ssh-ramdisk.sh"
  ( VM=$dir T=$dir/T
    die() { echo "DIED: $*"; exit 3; }
    log() { :; }; sshrd_status() { :; }
    sleep() { :; }   # the loop's 30 s pauses
    f() { bash -c "$boot" > "$VM/.runs-sshrd/boot-ramdisk.log" 2>&1 &
      eval "$loop"
      echo ANSWERED; }
    f ) 2>/dev/null || true
}
expect() { # expect <description> <pattern> <output>
  if printf '%s\n' "$3" | grep -qE "$2"; then echo "ok   $1"; else echo "FAIL $1: $3"; failures=$((failures + 1)); fi
}
out=$(run upload-failed 'echo "Sending RestoreRamDisk (232789749 bytes)..."; echo "Unable to send RestoreRamDisk component: Unable to upload data to device"; exit 255' never)
expect 'a failed upload stops the wait' '^DIED: sending the SSH ramdisk' "$out"
out=$(run still-sending 'command sleep 5; echo "Unable to send RestoreRamDisk"' 3)
expect 'an upload still running does not stop the wait' '^ANSWERED$' "$out"
out=$(run ended-otherwise 'echo "ERROR: Unable to place device into restore mode"; exit 1' 3)
expect 'another error, with the ramdisk up, does not stop the wait' '^ANSWERED$' "$out"
exit $((failures > 0))
