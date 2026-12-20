"""Small typed Win32 interface shared by the developer tools (64-bit Python)."""
import ctypes as C
from ctypes import wintypes as W
import mmap
import os
import struct

if os.name != "nt" or C.sizeof(C.c_void_p) != 8:
    raise RuntimeError("64-bit Windows Python is required")
k = C.WinDLL("kernel32", use_last_error=True)
p = C.WinDLL("psapi", use_last_error=True)


def bind(dll, name, result, *args):
    f = getattr(dll, name)
    f.restype, f.argtypes = result, args
    return f


PTR, SIZE, U64 = C.c_void_p, C.c_size_t, C.c_ulonglong
OpenProcess = bind(k, "OpenProcess", W.HANDLE, W.DWORD, W.BOOL, W.DWORD)
OpenThread = bind(k, "OpenThread", W.HANDLE, W.DWORD, W.BOOL, W.DWORD)
CloseHandle = bind(k, "CloseHandle", W.BOOL, W.HANDLE)
GetProcessTimes = bind(k, "GetProcessTimes", W.BOOL, W.HANDLE, PTR, PTR, PTR, PTR)
QueryFullProcessImageName = bind(k, "QueryFullProcessImageNameW", W.BOOL, W.HANDLE, W.DWORD, W.LPWSTR, PTR)
WaitForSingleObject = bind(k, "WaitForSingleObject", W.DWORD, W.HANDLE, W.DWORD)
TerminateProcess = bind(k, "TerminateProcess", W.BOOL, W.HANDLE, W.UINT)
ReadProcessMemory = bind(k, "ReadProcessMemory", W.BOOL, W.HANDLE, PTR, PTR, SIZE, PTR)
SuspendThread = bind(k, "SuspendThread", W.DWORD, W.HANDLE)
ResumeThread = bind(k, "ResumeThread", W.DWORD, W.HANDLE)
GetThreadContext = bind(k, "GetThreadContext", W.BOOL, W.HANDLE, PTR)
QueryThreadCycleTime = bind(k, "QueryThreadCycleTime", W.BOOL, W.HANDLE, PTR)
GetThreadDescription = bind(k, "GetThreadDescription", C.c_long, W.HANDLE, PTR)
LocalFree = bind(k, "LocalFree", PTR, PTR)
SetThreadDescription = bind(k, "SetThreadDescription", C.c_long, W.HANDLE, W.LPCWSTR)
GetCurrentThread = bind(k, "GetCurrentThread", W.HANDLE)
_CreateToolhelp32Snapshot = bind(k, "CreateToolhelp32Snapshot", W.HANDLE, W.DWORD, W.DWORD)
_Process32FirstW = bind(k, "Process32FirstW", W.BOOL, W.HANDLE, PTR)
_Process32NextW = bind(k, "Process32NextW", W.BOOL, W.HANDLE, PTR)
_Thread32First = bind(k, "Thread32First", W.BOOL, W.HANDLE, PTR)
_Thread32Next = bind(k, "Thread32Next", W.BOOL, W.HANDLE, PTR)
_EnumProcessModulesEx = bind(p, "EnumProcessModulesEx", W.BOOL, W.HANDLE, PTR, W.DWORD, PTR, W.DWORD)
_GetModuleInformation = bind(p, "GetModuleInformation", W.BOOL, W.HANDLE, PTR, PTR, W.DWORD)
_GetModuleFileNameExW = bind(p, "GetModuleFileNameExW", W.DWORD, W.HANDLE, PTR, W.LPWSTR, W.DWORD)
_INVALID_HANDLE = PTR(-1).value


class _ProcessEntry(C.Structure):
    _fields_ = [("size", W.DWORD), ("usage", W.DWORD), ("pid", W.DWORD),
                ("heap", SIZE), ("module", W.DWORD), ("threads", W.DWORD),
                ("parent", W.DWORD), ("priority", C.c_long), ("flags", W.DWORD),
                ("exe", W.WCHAR * 260)]


class _ThreadEntry(C.Structure):
    _fields_ = [(n, W.DWORD) for n in ("size", "usage", "tid", "pid")] + [
        ("base", C.c_long), ("delta", C.c_long), ("flags", W.DWORD)]


def check(ok):
    if not ok:
        raise C.WinError(C.get_last_error())
    return ok


def creation(h):
    times = (U64 * 4)()
    check(GetProcessTimes(h, *(C.byref(times, i * 8) for i in range(4))))
    return times[0]


def processes(details=False):
    """Enumerate names even when opening another user's process is denied."""
    h = _CreateToolhelp32Snapshot(2, 0)
    if h == _INVALID_HANDLE:
        check(False)
    rows = []
    try:
        e = _ProcessEntry(); e.size = C.sizeof(e)
        ref = C.byref(e)
        ok = _Process32FirstW(h, ref)
        while ok:
            if e.exe.lower() == "qemu-system-aarch64.exe":
                rows.append((e.pid, e.parent) if details else e.pid)
            ok = _Process32NextW(h, ref)
    finally:
        CloseHandle(h)
    return rows


def identity(pid):
    h = check(OpenProcess(0x1000, False, pid))
    try:
        path, n = C.create_unicode_buffer(32768), W.DWORD(32768)
        check(QueryFullProcessImageName(h, 0, path, C.byref(n)))
        return os.path.normcase(os.path.realpath(path.value)), creation(h)
    finally:
        CloseHandle(h)


def threads(pid, pattern):
    snap = _CreateToolhelp32Snapshot(4, 0)
    if snap == _INVALID_HANDLE:
        check(False)
    result = []
    try:
        e = _ThreadEntry(); e.size = C.sizeof(e)
        ref = C.byref(e)
        ok = _Thread32First(snap, ref)
        while ok:
            if e.pid == pid:
                h = OpenThread(0x100000 | 0x0800 | 0x0040 | 0x0008 | 0x0002, False, e.tid)
                if h:
                    name = PTR()
                    try:
                        status = GetThreadDescription(h, C.byref(name))
                        text = C.wstring_at(name) if status >= 0 and name.value else ""
                        if pattern.search(text):
                            result.append((e.tid, text, h)); h = None
                    finally:
                        if name.value:
                            LocalFree(name)
                        if h:
                            CloseHandle(h)
            ok = _Thread32Next(snap, ref)
    finally:
        CloseHandle(snap)
    return result


class ModuleInfo(C.Structure):
    _fields_ = [("base", PTR), ("size", W.DWORD), ("entry", PTR)]


def modules(h):
    entries, needed = (PTR * 4096)(), W.DWORD()
    check(_EnumProcessModulesEx(h, entries, C.sizeof(entries), C.byref(needed), 3))
    if needed.value > C.sizeof(entries):
        raise RuntimeError("module list exceeds buffer")
    rows = []
    m = ModuleInfo()
    m_ref, m_size = C.byref(m), C.sizeof(m)
    path = C.create_unicode_buffer(32768)
    path_len = len(path)
    for entry in entries[:needed.value // C.sizeof(PTR)]:
        check(_GetModuleInformation(h, entry, m_ref, m_size))
        check(_GetModuleFileNameExW(h, entry, path, path_len))
        rows.append((m.base, m.size, path.value))
    return rows


def pe(path):
    """Return preferred image base and executable section RVA ranges."""
    with open(path, "rb") as f:
        if f.read(2) != b"MZ":
            raise ValueError("not a PE image")
        f.seek(60); offset = struct.unpack("<I", f.read(4))[0]
        f.seek(offset); head = f.read(24)
        if head[:4] != b"PE\0\0":
            raise ValueError("invalid PE signature")
        count, optional = struct.unpack_from("<H", head, 6)[0], struct.unpack_from("<H", head, 20)[0]
        opt = f.read(optional)
        if struct.unpack_from("<H", opt)[0] != 0x20b:
            raise ValueError("expected PE32+ image")
        base = struct.unpack_from("<Q", opt, 24)[0]
        sections = []
        raw_sections = f.read(count * 40)
        for i in range(0, count * 40, 40):
            size, rva, raw = struct.unpack_from("<III", raw_sections, i + 8)
            if struct.unpack_from("<I", raw_sections, i + 36)[0] & 0x20000000:
                sections.append((rva, rva + max(size, raw)))
        return base, sections


def exports(path):
    """Named PE exports as (RVA, name); no PDB or symbol-server access."""
    with open(path, "rb") as f:
        if os.fstat(f.fileno()).st_size < 64:
            return []
        with mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as data:
            offset = struct.unpack_from("<I", data, 60)[0]
            count = struct.unpack_from("<H", data, offset + 6)[0]
            optional = struct.unpack_from("<H", data, offset + 20)[0]
            export_rva, export_size = struct.unpack_from("<II", data, offset + 24 + 112)
            if not export_rva:
                return []
            sections = [struct.unpack_from("<IIII", data, offset + 24 + optional + i * 40 + 8)
                        for i in range(count)]
            def at(rva):
                for virtual, start, raw, pointer in sections:
                    if start <= rva < start + max(virtual, raw):
                        return pointer + rva - start
                raise ValueError("export RVA outside sections")
            directory = at(export_rva)
            names = struct.unpack_from("<I", data, directory + 24)[0]
            functions, name_table, ordinals = struct.unpack_from("<III", data, directory + 28)
            if not names:
                return []
            nt_off = at(name_table)
            ord_off = at(ordinals)
            fn_off = at(functions)
            name_rvas = struct.unpack_from("<%dI" % names, data, nt_off)
            ord_vals = struct.unpack_from("<%dH" % names, data, ord_off)
            export_end = export_rva + export_size
            rows = []
            for name_rva, ordinal in zip(name_rvas, ord_vals):
                address = struct.unpack_from("<I", data, fn_off + ordinal * 4)[0]
                if address and not export_rva <= address < export_end:
                    start = at(name_rva)
                    end = data.find(b"\0", start)
                    if end < 0:
                        raise ValueError("unterminated export name")
                    rows.append((address, data[start:end].decode("ascii", "replace")))
            rows.sort()
            return rows
