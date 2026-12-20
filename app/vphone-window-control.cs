using System;
using System.Collections.Concurrent;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace VPhone {
    // A click-through layered window keeps the bezel above QEMU's separate SDL window.
    public sealed class PhoneFrame : Form {
        public static void Round(Control control, int radius) {
            if (control.Width < 2 * radius || control.Height < 2 * radius) return;
            using (var path = new System.Drawing.Drawing2D.GraphicsPath()) {
                int d = 2 * radius, w = control.Width, h = control.Height;
                path.AddArc(0, 0, d, d, 180, 90); path.AddArc(w - d, 0, d, d, 270, 90);
                path.AddArc(w - d, h - d, d, d, 0, 90); path.AddArc(0, h - d, d, d, 90, 90);
                path.CloseFigure();
                var previous = control.Region; control.Region = new Region(path);
                if (previous != null) previous.Dispose();
            }
        }
        int paintedWidth, paintedHeight, paintedAngle, paintedX, paintedY;
        Bitmap paintedSource;
        [StructLayout(LayoutKind.Sequential)] struct POINT { public int X, Y; public POINT(int x, int y) { X = x; Y = y; } }
        [StructLayout(LayoutKind.Sequential)] struct SIZE { public int Width, Height; public SIZE(int w, int h) { Width = w; Height = h; } }
        [StructLayout(LayoutKind.Sequential, Pack = 1)] struct BLENDFUNCTION { public byte Op, Flags, Alpha, Format; }
        [DllImport("user32.dll")] static extern bool UpdateLayeredWindow(IntPtr window, IntPtr dst, ref POINT position, ref SIZE size, IntPtr src, ref POINT origin, uint colorKey, ref BLENDFUNCTION blend, uint flags);
        [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
        [DllImport("user32.dll")] static extern IntPtr GetDC(IntPtr window);
        [DllImport("user32.dll")] static extern int ReleaseDC(IntPtr window, IntPtr dc);
        [DllImport("gdi32.dll")] static extern IntPtr CreateCompatibleDC(IntPtr dc);
        [DllImport("gdi32.dll")] static extern bool DeleteDC(IntPtr dc);
        [DllImport("gdi32.dll")] static extern IntPtr SelectObject(IntPtr dc, IntPtr obj);
        [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr obj);
        protected override CreateParams CreateParams { get { var p = base.CreateParams; p.ExStyle |= 0x80000 | 0x20 | 0x8000000 | 0x80; return p; } }
        protected override bool ShowWithoutActivation { get { return true; } }
        public PhoneFrame() { FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; }
        public void PaintFrame(Bitmap source, Rectangle bounds, int angle) {
            if (bounds.Width < 1 || bounds.Height < 1) return;
            if (paintedWidth == bounds.Width && paintedHeight == bounds.Height && paintedAngle == angle && paintedSource == source) {
                if (!Visible) Show();
                // Same picture: move only when the window actually moved, otherwise just keep it on top.
                uint flags = (paintedX == bounds.X && paintedY == bounds.Y) ? 0x0013u : 0x4010u;
                SetWindowPos(Handle, IntPtr.Zero, bounds.X, bounds.Y, bounds.Width, bounds.Height, flags);
                paintedX = bounds.X; paintedY = bounds.Y;
                return;
            }
            using (var picture = new Bitmap(bounds.Width, bounds.Height, PixelFormat.Format32bppPArgb)) {
                using (var g = Graphics.FromImage(picture)) {
                    g.CompositingMode = System.Drawing.Drawing2D.CompositingMode.SourceCopy;
                    g.InterpolationMode = System.Drawing.Drawing2D.InterpolationMode.HighQualityBicubic;
                    if (angle == 90) { g.TranslateTransform(bounds.Width, 0); g.RotateTransform(90); }
                    else if (angle == 180) { g.TranslateTransform(bounds.Width, bounds.Height); g.RotateTransform(180); }
                    else if (angle == 270) { g.TranslateTransform(0, bounds.Height); g.RotateTransform(270); }
                    int w = angle % 180 == 0 ? bounds.Width : bounds.Height;
                    int h = angle % 180 == 0 ? bounds.Height : bounds.Width;
                    g.DrawImage(source, new Rectangle(0, 0, w, h));
                }
                IntPtr screen = GetDC(IntPtr.Zero), memory = CreateCompatibleDC(screen), bitmap = picture.GetHbitmap(Color.FromArgb(0)), old = SelectObject(memory, bitmap);
                try {
                    var position = new POINT(bounds.X, bounds.Y); var size = new SIZE(bounds.Width, bounds.Height); var origin = new POINT(0, 0);
                    var blend = new BLENDFUNCTION { Op = 0, Alpha = 255, Format = 1 };
                    if (!UpdateLayeredWindow(Handle, screen, ref position, ref size, memory, ref origin, 0, ref blend, 2)) throw new System.ComponentModel.Win32Exception();
                } finally { SelectObject(memory, old); DeleteObject(bitmap); DeleteDC(memory); ReleaseDC(IntPtr.Zero, screen); }
            }
            if (!Visible) Show();
            paintedWidth = bounds.Width; paintedHeight = bounds.Height; paintedAngle = angle; paintedSource = source;
            paintedX = bounds.X; paintedY = bounds.Y;
            SetWindowPos(Handle, IntPtr.Zero, bounds.X, bounds.Y, bounds.Width, bounds.Height, 0x4010);
        }
    }
    // All connect/read/write/wait/close operations belong to background threads.
    public sealed class WindowControl : IDisposable {
        public readonly ConcurrentQueue<string> Replies = new ConcurrentQueue<string>();
        sealed class Request { public string Line; public int Generation; }
        readonly ConcurrentQueue<Request> outgoing = new ConcurrentQueue<Request>();
        volatile int generation;
        readonly AutoResetEvent wake = new AutoResetEvent(false);
        readonly int port;
        volatile bool stopped, connected;
        public WindowControl(int port) {
            this.port = port;
            new Thread(Run) { IsBackground = true, Name = "vphone control" }.Start();
        }
        public bool Send(string line, int expectedGeneration) {
            if (!connected || stopped || generation != expectedGeneration || line.IndexOfAny(new char[] {'\r', '\n'}) >= 0) return false;
            outgoing.Enqueue(new Request { Line = line, Generation = expectedGeneration }); wake.Set(); return true;
        }
        public void Dispose() { if (stopped) return; stopped = true; wake.Set(); } // Never join on the UI thread.
        void Run() {
            while (!stopped) {
                using (var client = new TcpClient()) {
                    Thread reader = null;
                    try {
                        client.Connect(IPAddress.Loopback, port);
                        client.NoDelay = true;
                        var stream = client.GetStream(); stream.WriteTimeout = 1000;
                        generation++; connected = true; Replies.Enqueue("connected " + generation);
                        reader = new Thread(() => {
                            try {
                                // Bound incoming lines; decode UTF-8 only once a full line arrives.
                                var bytes = new System.Collections.Generic.List<byte>();
                                while (!stopped) {
                                    int b = stream.ReadByte();
                                    if (b < 0) break;
                                    if (b == 10) {
                                        Replies.Enqueue(Encoding.UTF8.GetString(bytes.ToArray()).TrimEnd('\r'));
                                        bytes.Clear();
                                    } else { bytes.Add((byte)b); if (bytes.Count > 65536) break; }
                                }
                            } catch { } finally { connected = false; wake.Set(); }
                        }) { IsBackground = true, Name = "vphone control reader" };
                        reader.Start();
                        while (!stopped && connected) {
                            Request request;
                            while (connected && outgoing.TryDequeue(out request)) {
                                if (request.Generation != generation) continue;
                                byte[] bytes = Encoding.UTF8.GetBytes(request.Line + "\n");
                                stream.Write(bytes, 0, bytes.Length);
                            }
                            wake.WaitOne(100);
                        }
                    } catch { } finally {
                        connected = false; client.Close();
                        if (reader != null) reader.Join();
                        Request ignored; while (outgoing.TryDequeue(out ignored)) { }
                        Replies.Enqueue("disconnected");
                    }
                }
                if (!stopped) wake.WaitOne(500);
            }
            wake.Dispose();
        }
    }
}
