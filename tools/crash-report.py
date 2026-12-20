#!/usr/bin/env python3
"""Read an emulator crash: the record in qemu.err.log, or a crash-*.dmp file.

Since 0.5.29 a crash of the emulator leaves lines that begin with "vphone: crash:" in
qemu.err.log and a small dump file in the phone folder (docs/guide/troubleshooting.md).
This prints them with the frames in the emulator's own code turned into function names and
source lines. Frames in other modules (a graphics driver, Windows) stay module and offset.

  python tools/crash-report.py qemu.err.log
  python tools/crash-report.py crash-20261211-190350.dmp
  python tools/crash-report.py qemu.err.log --exe path/to/qemu-system-aarch64.exe

The emulator must be the same build the crash came from: use the one from that release's
installer. Names need llvm-symbolizer (MSYS2: pacman -S mingw-w64-clang-x86_64-llvm); without
it the offsets are printed as they are. From a dump only the faulting address is named; for
every thread's stack open the dump in a debugger: lldb -c crash.dmp qemu-system-aarch64.exe
"""
import argparse
import mmap
import os
import re
import shutil
import struct
import subprocess
import sys

EXE = 'qemu-system-aarch64.exe'
CODES = {
    0xC0000005: 'access violation', 0xC000001D: 'illegal instruction',
    0xC0000094: 'integer division by zero', 0xC00000FD: 'stack overflow',
    0xC0000409: 'fast fail (abort, stack buffer check)', 0x80000003: 'breakpoint',
    0xC0000374: 'heap corruption', 0xE06D7363: 'C++ exception',
}


def find_exe(given):
    if given:
        return given
    local = os.environ.get('LOCALAPPDATA')
    path = os.path.join(local, 'Programs', 'vphone-windows', 'bin', EXE) if local else ''
    return path if path and os.path.exists(path) else None


def find_symbolizer(given):
    if given:
        return given
    found = shutil.which('llvm-symbolizer')
    if found:
        return found
    for root in (r'C:\msys64', r'D:\msys64'):
        path = os.path.join(root, 'clang64', 'bin', 'llvm-symbolizer.exe')
        if os.path.exists(path):
            return path
    return None


def names(exe, symbolizer, offsets):
    """Function and source line for each offset into the emulator; {} when that cannot be done."""
    if not offsets or not exe or not symbolizer:
        return {}
    command = [symbolizer, '--obj=' + exe, '--relative-address', '--functions=linkage',
               '--demangle', '--inlines', '--basenames']
    try:
        out = subprocess.run(command, input='\n'.join(hex(o) for o in offsets) + '\n',
                             capture_output=True, text=True, timeout=600).stdout
    except (OSError, subprocess.SubprocessError):
        return {}
    result = {}
    for offset, block in zip(offsets, out.strip().split('\n\n')):
        lines = [line.strip() for line in block.splitlines() if line.strip()]
        pairs = ['%s (%s)' % (lines[i], lines[i + 1]) for i in range(0, len(lines) - 1, 2)]
        if pairs and not pairs[0].startswith('??'):
            result[offset] = ' <- inlined into '.join(pairs)
    return result


def read_log(path, exe, symbolizer):
    with open(path, encoding='utf-8', errors='replace') as handle:
        lines = [line.rstrip('\n') for line in handle if 'vphone: crash:' in line
                 or 'metal2vulkan: an exception' in line
                 or 'metal2vulkan: device lost:' in line]
    if not lines:
        print('No line with "vphone: crash:" in', path)
        return 1
    pattern = re.compile(re.escape(EXE) + r'\+0x([0-9a-fA-F]+)', re.IGNORECASE)
    offsets = sorted({int(m.group(1), 16) for line in lines for m in pattern.finditer(line)})
    named = names(exe, symbolizer, offsets)
    for line in lines:
        match = pattern.search(line)
        extra = named.get(int(match.group(1), 16)) if match else None
        print(line + ('    ' + extra if extra else ''))
    note(exe, symbolizer, offsets, named)
    return 0


def note(exe, symbolizer, offsets, named):
    if offsets and not named:
        if not exe:
            print('\nNo names: give the emulator of that release with --exe.')
        elif not symbolizer:
            print('\nNo names: llvm-symbolizer was not found (see --help).')
        else:
            print('\nNo names: llvm-symbolizer gave none for', exe)


def read_dump(path, exe, symbolizer):
    with open(path, 'rb') as handle:
        size_file = os.fstat(handle.fileno()).st_size
        if size_file < 16:
            print(path, 'is not a minidump')
            return 1
        with mmap.mmap(handle.fileno(), 0, access=mmap.ACCESS_READ) as data:
            return _parse_dump(path, data, exe, symbolizer)


def _parse_dump(path, data, exe, symbolizer):
    if data[:4] != b'MDMP':
        print(path, 'is not a minidump')
        return 1
    count, directory = struct.unpack_from('<II', data, 8)
    streams = {}
    for i in range(count):
        kind, size, rva = struct.unpack_from('<III', data, directory + 12 * i)
        streams[kind] = (rva, size)
    modules = []
    if 4 in streams:
        rva = streams[4][0]
        (number,) = struct.unpack_from('<I', data, rva)
        for i in range(number):
            at = rva + 4 + 108 * i
            base, size, _, _, name_rva = struct.unpack_from('<QIIII', data, at)
            _, _, version_ms, version_ls = struct.unpack_from('<IIII', data, at + 24)
            (length,) = struct.unpack_from('<I', data, name_rva)
            full = data[name_rva + 4:name_rva + 4 + length].decode('utf-16-le', 'replace')
            version = '%d.%d.%d.%d' % (version_ms >> 16, version_ms & 0xFFFF,
                                       version_ls >> 16, version_ls & 0xFFFF)
            modules.append((base, size, full.replace('/', '\\').split('\\')[-1], version))

    def where(address):
        for base, size, name, _ in modules:
            if base <= address < base + size:
                return name, address - base
        return None, address

    if 6 not in streams:
        print('The dump has no exception record.')
        return 1
    rva = streams[6][0]
    thread, _, code, _, _, address, parameters = struct.unpack_from('<IIIIQQI', data, rva)
    information = struct.unpack_from('<15Q', data, rva + 40)
    name, offset = where(address)
    place = '%s+0x%x' % (name, offset) if name else '0x%x (no module)' % address
    print('exception 0x%08x (%s) at %s, thread %d' % (code, CODES.get(code, 'see ntstatus.h'),
                                                      place, thread))
    if code == 0xC0000005 and parameters >= 2:
        kind = {0: 'read of', 1: 'write to', 8: 'execution of'}.get(information[0], 'access to')
        print('access violation: %s address 0x%x' % (kind, information[1]))
    offsets = [offset] if name and name.lower() == EXE else []
    named = names(exe, symbolizer, offsets)
    if named:
        print('in the emulator:', named[offset])
    note(exe, symbolizer, offsets, named)
    for base, size, module, version in modules:
        if base <= address < base + size and version != '0.0.0.0':
            print('that module is version', version)
    print('\nModules that look like graphics drivers or overlays:')
    for base, size, module, version in sorted(modules, key=lambda m: m[2].lower()):
        low = module.lower()
        if re.search(r'^(nv|amd|ati|ig[0-9dx]|vk|vulkan)|vulkan|overlay|hook', low):
            print('  %-32s %s' % (module, version))
    print('\nEvery thread\'s stack: lldb -c %s %s' % (os.path.basename(path), EXE))
    return 0


def main():
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('file', help='qemu.err.log, qemu.err.crash.log or a crash-*.dmp')
    parser.add_argument('--exe', help='the emulator of the release the crash came from')
    parser.add_argument('--symbolizer', help='path of llvm-symbolizer')
    arguments = parser.parse_args()
    exe = find_exe(arguments.exe)
    symbolizer = find_symbolizer(arguments.symbolizer)
    with open(arguments.file, 'rb') as handle:
        dump = handle.read(4) == b'MDMP'
    return (read_dump if dump else read_log)(arguments.file, exe, symbolizer)


if __name__ == '__main__':
    sys.exit(main())
