# Stream a stopped phone to/from a standard ZIP64 archive. No Apple files are bundled.
[CmdletBinding(DefaultParameterSetName='Export')]
param(
    [Parameter(Mandatory=$true, ParameterSetName='Export')][switch]$Export,
    [Parameter(Mandatory=$true, ParameterSetName='Import')][switch]$Import,
    [Parameter(Mandatory=$true)][string]$VM,
    [Parameter(Mandatory=$true)][string]$File,
    [string]$Log = (Join-Path $env:TEMP 'vphone-transfer.log')
)
$ErrorActionPreference = 'Stop'
try {
    $Log = [IO.Path]::GetFullPath($Log)
    [void][IO.Directory]::CreateDirectory((Split-Path $Log -Parent))
    Set-Content -LiteralPath $Log -Value 'STEP 1/3 Check phone and archive' -Encoding UTF8
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    if (-not ('VPhoneTransfer' -as [type])) { Add-Type -ReferencedAssemblies System.IO.Compression, System.IO.Compression.FileSystem, System.Xml @'
using System;
using System.IO;
using System.IO.Compression;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Xml;
using Microsoft.Win32.SafeHandles;

public sealed class VPhoneTransfer {
    [DllImport("kernel32.dll", SetLastError=true)]
    static extern bool DeviceIoControl(SafeFileHandle h, uint code, IntPtr input, int inSize, IntPtr output, int outSize, out int returned, IntPtr overlapped);
    [StructLayout(LayoutKind.Sequential)]
    struct Range { public long Offset, Length; }
    [DllImport("kernel32.dll", SetLastError=true, EntryPoint="DeviceIoControl")]
    static extern bool QueryRange(SafeFileHandle h, uint code, ref Range input, int inSize, out Range output, int outSize, out int returned, IntPtr overlapped);
    [DllImport("kernel32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
    static extern bool GetDiskFreeSpaceEx(string folder, out ulong available, out ulong total, out ulong free);
    readonly string log;
    readonly byte[] buffer = new byte[1024 * 1024];
    readonly uint[] table = new uint[256];
    long done, total;
    int percent = -1;
    public VPhoneTransfer(string logFile) {
        log = logFile;
        for (uint i=0; i<256; i++) { uint c=i; for(int j=0;j<8;j++) c=(c&1)!=0 ? 0xedb88320U^(c>>1) : c>>1; table[i]=c; }
    }
    void Line(string text) { System.IO.File.AppendAllText(log, text + Environment.NewLine, Encoding.UTF8); }
    void Cancel() { if (System.IO.File.Exists(log + ".cancel")) throw new OperationCanceledException("Cancelled."); }
    void Progress(int count) {
        done += count;
        int p = total == 0 ? 100 : (int)(done * 100 / total);
        if (p != percent) { percent=p; Line("PROGRESS " + p + "%"); }
    }
    static string Root(string path) { return Path.GetFullPath(path).TrimEnd('\\') + "\\"; }
    static string SafePath(string root, string name) {
        // Reject Windows aliases, ADS, rooted paths and traversal, including directory entries.
        string rel = name.Replace('/', '\\').TrimEnd('\\');
        if (rel.Length == 0 || Path.IsPathRooted(rel)) throw new IOException("Unsafe ZIP path: " + name);
        foreach(string part in rel.Split('\\')) {
            string stem=part.Split('.')[0].ToUpperInvariant();
            if (part.Length==0 || part=="." || part==".." || part.EndsWith(".") || part.EndsWith(" ") || part.IndexOfAny(Path.GetInvalidFileNameChars())>=0 ||
                stem=="CON" || stem=="PRN" || stem=="AUX" || stem=="NUL" || System.Text.RegularExpressions.Regex.IsMatch(stem, "^(COM|LPT)[0-9]$")) throw new IOException("Unsafe ZIP path: " + name);
        }
        string full = Path.GetFullPath(Path.Combine(root, rel));
        if (!full.StartsWith(root, StringComparison.OrdinalIgnoreCase)) throw new IOException("Unsafe ZIP path: " + name);
        return full;
    }
    static void NoLinks(string root, string path) {
        for (string p=path; p!=null; p=Path.GetDirectoryName(p)) {
            if ((System.IO.File.Exists(p) || Directory.Exists(p)) && (System.IO.File.GetAttributes(p)&FileAttributes.ReparsePoint)!=0) throw new IOException("Links are not supported: " + p);
            if (p.Equals(root.TrimEnd('\\'), StringComparison.OrdinalIgnoreCase)) break;
        }
    }
    static readonly string[] required = { "Disk.img", "nvram.bin", "ecid", "config.plist" };
    static List<string> Roms(Stream config) {
        var xml = new XmlDocument(); xml.XmlResolver=null;
        var settings = new XmlReaderSettings { DtdProcessing=DtdProcessing.Ignore, XmlResolver=null };
        using(var reader=XmlReader.Create(config,settings)) xml.Load(reader);
        string rom="AVPBooter.vresearch1.bin", sep="AVPSEPBooter.vresearch1.bin";
        XmlNode dict=xml.SelectSingleNode("/plist/dict/key[.='romImages']/following-sibling::*[1]");
        if(dict!=null) for(int i=0;i+1<dict.ChildNodes.Count;i++) {
            if(dict.ChildNodes[i].InnerText=="avpBooter") rom=dict.ChildNodes[i+1].InnerText;
            if(dict.ChildNodes[i].InnerText=="avpSEPBooter") sep=dict.ChildNodes[i+1].InnerText;
        }
        return new List<string> { rom, sep };
    }
    static bool Excluded(string name) {
        return name.Equals(".qemu.pid",StringComparison.OrdinalIgnoreCase) || name.EndsWith(".log",StringComparison.OrdinalIgnoreCase) || name.EndsWith(".incomplete",StringComparison.OrdinalIgnoreCase) ||
            name.EndsWith(".lock",StringComparison.OrdinalIgnoreCase) || name.EndsWith(".lck",StringComparison.OrdinalIgnoreCase) || name.StartsWith(".lock",StringComparison.OrdinalIgnoreCase) || name.Equals("lock",StringComparison.OrdinalIgnoreCase);
    }
    static void AddFile(Dictionary<string,string> files, string root, string path) {
        NoLinks(root,path);
        if(Directory.Exists(path)) { foreach(string child in Directory.GetFileSystemEntries(path)) AddFile(files,root,child); return; }
        if(!System.IO.File.Exists(path)) throw new IOException("Missing phone file: " + path);
        string rel=path.Substring(root.Length).Replace('\\','/');
        SafePath(root,rel);
        if(!Excluded(Path.GetFileName(path))) files[rel]=path;
    }
    public void Export(string vm, string file) {
        string root=Root(vm); file=Path.GetFullPath(file);
        if(file.StartsWith(root,StringComparison.OrdinalIgnoreCase)) throw new IOException("Save the archive outside the phone folder.");
        if(System.IO.File.Exists(file)) throw new IOException("Choose a new archive file; this file already exists.");
        foreach(string name in required) if(!System.IO.File.Exists(SafePath(root,name))) throw new IOException("Missing phone file: " + name);
        // Keep this handle throughout export so QEMU cannot start while the disk is copied.
        NoLinks(root,SafePath(root,"Disk.img"));
        using(var disk=new FileStream(SafePath(root,"Disk.img"),FileMode.Open,FileAccess.Read,FileShare.None,buffer.Length)) {
            var files=new Dictionary<string,string>(StringComparer.OrdinalIgnoreCase);
            foreach(string path in Directory.GetFiles(root)) AddFile(files,root,path);
            // Runtime reads the two ROM paths in config.plist; firmware/restore trees are unused.
            using(var config=System.IO.File.OpenRead(SafePath(root,"config.plist"))) foreach(string rom in Roms(config)) AddFile(files,root,SafePath(root,rom));
            string sep=SafePath(root,"SEPStorage"); if(Directory.Exists(sep)) AddFile(files,root,sep);
            // Game-control profiles (Phone > Game controls > Edit) are small user data in the phone folder.
            string controls=SafePath(root,"controls"); if(Directory.Exists(controls)) AddFile(files,root,controls);
            foreach(string path in files.Values) total=checked(total+new FileInfo(path).Length);
            Cancel(); Line("STEP 2/3 Export phone");
            bool created=false;
            try {
                // Create replaces a .part left by a killed export; it still fails while another export holds it open.
                using(var output=new FileStream(file+".part",FileMode.Create,FileAccess.Write,FileShare.None)) {
                    created=true;
                    using(var zip=new ZipArchive(output,ZipArchiveMode.Create,true)) foreach(var pair in files) {
                        Cancel();
                        var entry=zip.CreateEntry(pair.Key,CompressionLevel.Fastest);
                        using(var target=entry.Open()) {
                            if(pair.Key.Equals("Disk.img",StringComparison.OrdinalIgnoreCase)) CopyDisk(disk,target);
                            else using(var source=new FileStream(pair.Value,FileMode.Open,FileAccess.Read,FileShare.Read,buffer.Length)) Copy(source,target,source.Length,false,null);
                        }
                    }
                }
                Cancel(); Line("STEP 3/3 Finish archive");
                System.IO.File.Move(file+".part",file); created=false;
            } finally { if(created) System.IO.File.Delete(file+".part"); }
        }
        Line("DONE " + file);
    }
    void CopyDisk(FileStream source, Stream target) {
        while(source.Position<source.Length) {
            Cancel(); long pos=source.Position;
            var query=new Range { Offset=pos, Length=source.Length-pos }; Range range; int returned;
            bool ok=QueryRange(source.SafeFileHandle,0x940cf,ref query,16,out range,16,out returned,IntPtr.Zero);
            // Unsupported filesystems still work through the ordinary streamed copy.
            if(!ok && Marshal.GetLastWin32Error()!=234) { Copy(source,target,source.Length-pos,false,null); return; }
            long start=returned==0 ? source.Length : range.Offset;
            long end=returned==0 ? source.Length : checked(range.Offset+range.Length);
            if(start<pos || end<=pos || end>source.Length) { Copy(source,target,source.Length-pos,false,null); return; }
            Array.Clear(buffer,0,buffer.Length);
            while(pos<start) {
                Cancel(); int n=(int)Math.Min(buffer.Length,start-pos);
                target.Write(buffer,0,n); pos+=n; Progress(n);
            }
            source.Position=pos;
            while(pos<end) {
                Cancel(); int n=source.Read(buffer,0,(int)Math.Min(buffer.Length,end-pos));
                if(n==0) throw new IOException("Disk length changed during export.");
                target.Write(buffer,0,n); pos+=n; Progress(n);
            }
        }
    }
    // ZipArchive on .NET Framework does not check CRC32 while extracting. Read the central
    // directory (including ZIP64) and compare CRCs ourselves as well as uncompressed lengths.
    static List<uint> Crcs(FileStream file) {
        var reader=new BinaryReader(file,Encoding.UTF8,true);
        int tail=(int)Math.Min(file.Length,65557); file.Position=file.Length-tail;
        byte[] end=reader.ReadBytes(tail); int e=-1;
        for(int i=tail-22;i>=0;i--) if(BitConverter.ToUInt32(end,i)==0x06054b50 && i+22+BitConverter.ToUInt16(end,i+20)==tail) { e=i; break; }
        if(e<0) throw new IOException("Invalid ZIP end record.");
        if(BitConverter.ToUInt16(end,e+4)!=0 || BitConverter.ToUInt16(end,e+6)!=0) throw new IOException("Split ZIP archives are not supported.");
        long offset=BitConverter.ToUInt32(end,e+16), count=BitConverter.ToUInt16(end,e+10);
        if(offset==uint.MaxValue || count==ushort.MaxValue) {
            file.Position=file.Length-tail+e-20;
            if(reader.ReadUInt32()!=0x07064b50 || reader.ReadUInt32()!=0) throw new IOException("Invalid ZIP64 locator.");
            long zip64=reader.ReadInt64(); file.Position=zip64;
            if(reader.ReadUInt32()!=0x06064b50) throw new IOException("Invalid ZIP64 record.");
            file.Position=zip64+32; count=reader.ReadInt64(); file.Position=zip64+48; offset=reader.ReadInt64();
        }
        if(count<0 || count>int.MaxValue || offset<0 || offset>file.Length) throw new IOException("Invalid ZIP directory.");
        file.Position=offset; var crcs=new List<uint>();
        for(long i=0;i<count;i++) {
            long at=file.Position;
            if(reader.ReadUInt32()!=0x02014b50) throw new IOException("Invalid ZIP directory entry.");
            file.Position=at+16; crcs.Add(reader.ReadUInt32()); file.Position=at+28;
            int name=reader.ReadUInt16(), extra=reader.ReadUInt16(), comment=reader.ReadUInt16();
            file.Position=at+46+name+extra+comment;
        }
        return crcs;
    }
    void Copy(Stream source, Stream target, long length, bool sparse, uint? expected) {
        long copied=0; uint crc=uint.MaxValue;
        while(copied<length) {
            Cancel(); int n=source.Read(buffer,0,(int)Math.Min(buffer.Length,length-copied));
            if(n==0) throw new IOException("Truncated ZIP entry or source file.");
            if(expected.HasValue) for(int i=0;i<n;i++) crc=table[(crc^buffer[i])&255]^(crc>>8);
            bool zero=sparse;
            if(zero) { int i=0; for(;i+8<=n;i+=8) if(BitConverter.ToUInt64(buffer,i)!=0) {zero=false; break;} if(zero) for(;i<n;i++) if(buffer[i]!=0) {zero=false; break;} }
            if(zero) target.Seek(n,SeekOrigin.Current); else target.Write(buffer,0,n);
            copied+=n; Progress(n);
        }
        if(source.ReadByte()!=-1) throw new IOException("Entry length changed.");
        if(expected.HasValue && (crc^uint.MaxValue)!=expected.Value) throw new IOException("ZIP checksum mismatch.");
    }
    public void Import(string file, string vm) {
        string root=Root(vm); var created=new List<string>(); var dirs=new List<string>();
        if(Directory.Exists(root) && Directory.GetFileSystemEntries(root).Length!=0) throw new IOException("Import needs an empty folder.");
        NoLinks(root,root.TrimEnd('\\'));
        using(var input=new FileStream(file,FileMode.Open,FileAccess.Read,FileShare.Read)) {
            var crcs=Crcs(input); input.Position=0;
            using(var zip=new ZipArchive(input,ZipArchiveMode.Read,true)) {
                var names=new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                if(crcs.Count!=zip.Entries.Count) throw new IOException("Invalid ZIP entry count.");
                foreach(var entry in zip.Entries) {
                    Cancel(); string path=SafePath(root,entry.FullName);
                    if(!names.Add(path)) throw new IOException("Duplicate ZIP path: " + entry.FullName);
                    if(((entry.ExternalAttributes>>16)&0xf000)==0xa000) throw new IOException("ZIP links are not supported.");
                    total=checked(total+entry.Length);
                }
                foreach(string name in required) if(!names.Contains(SafePath(root,name)) || zip.GetEntry(name)==null || zip.GetEntry(name).Length==0) throw new IOException("Missing phone file in ZIP: " + name);
                using(var config=zip.GetEntry("config.plist").Open()) foreach(string rom in Roms(config)) if(!names.Contains(SafePath(root,rom))) throw new IOException("Missing ROM in ZIP: " + rom);
                // DriveInfo rejects \\server\share, so ask the nearest existing folder instead. If the share
                // cannot say, go on: a real shortage still stops the copy with a write error.
                string probe=root; while(probe!=null && !Directory.Exists(probe)) probe=Path.GetDirectoryName(probe.TrimEnd('\\'));
                ulong available, unused1, unused2;
                if(probe!=null && GetDiskFreeSpaceEx(probe,out available,out unused1,out unused2) && available<(ulong)total) throw new IOException("Not enough free space for the uncompressed phone.");
                Line("STEP 2/3 Import phone");
                try {
                    MakeDirectory(root.TrimEnd('\\'),dirs);
                    // CreateNew prevents overwriting files added after the initial empty check.
                    for(int i=0;i<zip.Entries.Count;i++) {
                        Cancel(); var entry=zip.Entries[i]; string path=SafePath(root,entry.FullName); NoLinks(root,path);
                        if(entry.FullName.EndsWith("/") || entry.FullName.EndsWith("\\")) { MakeDirectory(path,dirs); continue; }
                        MakeDirectory(Path.GetDirectoryName(path),dirs);
                        using(var target=new FileStream(path,FileMode.CreateNew,FileAccess.ReadWrite,FileShare.None,buffer.Length)) {
                            created.Add(path); bool sparse=entry.FullName.Equals("Disk.img",StringComparison.OrdinalIgnoreCase);
                            if(sparse) { int returned; if(!DeviceIoControl(target.SafeFileHandle,0x900c4,IntPtr.Zero,0,IntPtr.Zero,0,out returned,IntPtr.Zero)) throw new IOException("Could not create a sparse Disk.img."); target.SetLength(entry.Length); }
                            using(var source=entry.Open()) Copy(source,target,entry.Length,sparse,crcs[i]);
                            if(target.Length!=entry.Length) throw new IOException("Import length mismatch: " + entry.FullName);
                        }
                    }
                    Cancel(); Line("STEP 3/3 Verify phone");
                    foreach(string name in required) if(!System.IO.File.Exists(SafePath(root,name))) throw new IOException("Missing imported file: " + name);
                } catch {
                    for(int i=created.Count-1;i>=0;i--) System.IO.File.Delete(created[i]);
                    for(int i=dirs.Count-1;i>=0;i--) if(Directory.Exists(dirs[i]) && Directory.GetFileSystemEntries(dirs[i]).Length==0) Directory.Delete(dirs[i]);
                    throw;
                }
            }
        }
        Line("DONE " + root.TrimEnd('\\'));
    }
    static void MakeDirectory(string path, List<string> dirs) {
        if(Directory.Exists(path)) return;
        string parent=Path.GetDirectoryName(path); if(parent!=null) MakeDirectory(parent,dirs);
        Directory.CreateDirectory(path); dirs.Add(path);
    }
}
'@ }
    $worker = New-Object VPhoneTransfer($Log)
    if ($Export) { $worker.Export([IO.Path]::GetFullPath($VM), [IO.Path]::GetFullPath($File)) }
    else { $worker.Import([IO.Path]::GetFullPath($File), [IO.Path]::GetFullPath($VM)) }
} catch {
    $reason = $_.Exception.GetBaseException().Message -replace '[\r\n]+', ' '
    try { Add-Content -LiteralPath $Log -Value "FAILED $reason" -Encoding UTF8 } catch {}
    Write-Error $reason -ErrorAction Continue
    exit 1
}
