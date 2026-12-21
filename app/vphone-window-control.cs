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
    public sealed class ShellForm : Form {
        public event EventHandler ThemeChanged;

        protected override void WndProc(ref Message message) {
            base.WndProc(ref message);
            if (message.Msg == 0x001A || message.Msg == 0x0015 || message.Msg == 0x031A) {
                var changed = ThemeChanged;
                if (changed != null) changed(this, EventArgs.Empty);
            }
        }
    }

    public sealed class FramePopup : ContextMenuStrip {
        protected override void WndProc(ref Message message) {
            if (message.Msg == 0x0200) {
                int point = unchecked((int)message.LParam.ToInt64());
                var hit = GetItemAt((short)point, (short)(point >> 16)) as FrameMenuCategory;
                if (hit != null) {
                    // WinForms can change the selected row before the item's hover event runs.
                    foreach (ToolStripItem item in Items) {
                        var category = item as FrameMenuCategory;
                        if (category != null && category != hit && category.DropDown.Visible) return;
                    }
                }
            }
            base.WndProc(ref message);
        }
    }

    public sealed class FrameMenuCategory : ToolStripMenuItem {
        protected override void OnMouseEnter(EventArgs e) {
            // In the hamburger, crossing another row on the way to a submenu must not open it.
            if (!(Owner is ContextMenuStrip)) base.OnMouseEnter(e);
        }
    }

    public sealed class FrameMenuRenderer : ToolStripSystemRenderer {
        public readonly Color Surface, Text, Muted, Hover, Border, Link;
        public readonly bool HighContrast;
        public readonly int Radius;

        public FrameMenuRenderer(int radius) {
            Radius = radius;
            HighContrast = SystemInformation.HighContrast;
            bool dark = !HighContrast && object.Equals(Microsoft.Win32.Registry.GetValue(
                @"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize",
                "AppsUseLightTheme", 1), 0);
            Surface = HighContrast ? SystemColors.Menu : dark ? Color.FromArgb(32, 32, 32) : Color.FromArgb(249, 249, 249);
            Text = HighContrast ? SystemColors.MenuText : dark ? Color.WhiteSmoke : Color.FromArgb(27, 27, 27);
            Muted = HighContrast ? SystemColors.GrayText : dark ? Color.Silver : Color.FromArgb(88, 88, 88);
            Hover = HighContrast ? SystemColors.Highlight : dark ? Color.FromArgb(57, 57, 57) : Color.FromArgb(230, 230, 230);
            Border = HighContrast ? SystemColors.WindowText : dark ? Color.FromArgb(75, 75, 75) : Color.FromArgb(210, 210, 210);
            Link = HighContrast ? SystemColors.HotTrack : dark ? Color.FromArgb(153, 207, 255) : Color.FromArgb(0, 83, 163);
        }

        protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e) {
            e.Graphics.Clear(Surface);
        }

        protected override void OnRenderToolStripBorder(ToolStripRenderEventArgs e) {
            if (!(e.ToolStrip is ToolStripDropDown)) return;
            using (var pen = new Pen(Border))
            using (var outline = PhoneFrame.RoundedPath(new Rectangle(0, 0, e.ToolStrip.Width - 1, e.ToolStrip.Height - 1), HighContrast ? 0 : Radius))
                e.Graphics.DrawPath(pen, outline);
        }

        protected override void OnRenderMenuItemBackground(ToolStripItemRenderEventArgs e) {
            if (!e.Item.Selected && !e.Item.Pressed) return;
            using (var brush = new SolidBrush(Hover))
            using (var shape = PhoneFrame.RoundedPath(new Rectangle(1, 0, e.Item.Width - 2, e.Item.Height), HighContrast ? 0 : Radius / 2))
                e.Graphics.FillPath(brush, shape);
        }

        private Color ItemText(ToolStripItem item) {
            if (!item.Enabled) return Muted;
            return HighContrast && (item.Selected || item.Pressed) ? SystemColors.HighlightText : Text;
        }

        protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e) {
            if (e.ToolStrip is ToolStripDropDown) e.TextColor = ItemText(e.Item);
            base.OnRenderItemText(e);
        }

        protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e) {
            e.ArrowColor = ItemText(e.Item);
            base.OnRenderArrow(e);
        }

        protected override void OnRenderSeparator(ToolStripSeparatorRenderEventArgs e) {
            using (var pen = new Pen(Border))
                e.Graphics.DrawLine(pen, Radius, e.Item.Height / 2, e.Item.Width - Radius, e.Item.Height / 2);
        }

        protected override void OnRenderItemCheck(ToolStripItemImageRenderEventArgs e) {
            TextRenderer.DrawText(e.Graphics, "\u2713", e.Item.Font, e.ImageRectangle, ItemText(e.Item),
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding);
        }
    }

    // A layered window keeps the bezel above QEMU's separate SDL window. Transparent pixels pass
    // clicks through to the screen; the opaque bezel edges resize the shell window.
    public sealed class PhoneFrame : Form {
        internal static System.Drawing.Drawing2D.GraphicsPath RoundedPath(Rectangle bounds, int radius) {
            var path = new System.Drawing.Drawing2D.GraphicsPath();
            if (bounds.Width <= 0 || bounds.Height <= 0) return path;
            int d = Math.Min(2 * radius, Math.Min(bounds.Width, bounds.Height));
            if (d == 0) { path.AddRectangle(bounds); return path; }
            path.AddArc(bounds.Left, bounds.Top, d, d, 180, 90);
            path.AddArc(bounds.Right - d, bounds.Top, d, d, 270, 90);
            path.AddArc(bounds.Right - d, bounds.Bottom - d, d, d, 0, 90);
            path.AddArc(bounds.Left, bounds.Bottom - d, d, d, 90, 90);
            path.CloseFigure();
            return path;
        }

        public static void Round(Control control, int radius) {
            if (control.Width < 2 * radius || control.Height < 2 * radius) return;
            using (var path = RoundedPath(new Rectangle(Point.Empty, control.Size), radius)) {
                var previous = control.Region; control.Region = new Region(path);
                if (previous != null) previous.Dispose();
            }
        }
        public static Cursor CursorFor(int edge) {
            if (edge == 5 || edge == 10) return Cursors.SizeNWSE;
            if (edge == 6 || edge == 9) return Cursors.SizeNESW;
            if (edge == 1 || edge == 2) return Cursors.SizeWE;
            if (edge == 4 || edge == 8) return Cursors.SizeNS;
            return Cursors.Default;
        }
        public static int EdgeAt(Rectangle client, Point p, int grip) {
            int edge = 0;
            if (p.X <= grip) edge |= 1; else if (p.X >= client.Width - grip) edge |= 2;
            if (p.Y <= grip) edge |= 4; else if (p.Y >= client.Height - grip) edge |= 8;
            return edge;
        }
        public static void ResizeFromDrag(Form owner, int edge, Rectangle start, Point startMouse, Point nowMouse) {
            if (owner == null || edge == 0 || start.Width < 1 || start.Height < 1) return;
            int dx = nowMouse.X - startMouse.X, dy = nowMouse.Y - startMouse.Y;
            bool left = (edge & 1) != 0, right = (edge & 2) != 0, top = (edge & 4) != 0, bottom = (edge & 8) != 0;
            double sx = 1.0, sy = 1.0;
            if (right) sx = (start.Width + dx) / (double)start.Width;
            if (left) sx = (start.Width - dx) / (double)start.Width;
            if (bottom) sy = (start.Height + dy) / (double)start.Height;
            if (top) sy = (start.Height - dy) / (double)start.Height;
            double s = sx;
            if ((left || right) && (top || bottom)) s = Math.Abs(sx - 1.0) >= Math.Abs(sy - 1.0) ? sx : sy;
            else if (top || bottom) s = sy;
            if (s < 0.25) s = 0.25;
            Rectangle area = Screen.FromControl(owner).WorkingArea;
            double most = Math.Min(area.Width / (double)start.Width, area.Height / (double)start.Height);
            if (s > most) s = most;
            int w = Math.Max(80, (int)Math.Round(start.Width * s));
            int h = Math.Max(120, (int)Math.Round(start.Height * s));
            int x = start.X, y = start.Y;
            if (left) x = start.Right - w;
            if (top) y = start.Bottom - h;
            if (x < area.Left) x = area.Left;
            if (y < area.Top) y = area.Top;
            if (x + w > area.Right) x = area.Right - w;
            if (y + h > area.Bottom) y = area.Bottom - h;
            owner.Bounds = new Rectangle(x, y, w, h);
        }
        public event EventHandler EdgeResize;
        int paintedWidth, paintedHeight, paintedAngle, paintedX, paintedY;
        Bitmap paintedSource, hitPicture;
        int dragEdge;
        Point dragMouse;
        Rectangle dragOwner;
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
        protected override CreateParams CreateParams { get { var p = base.CreateParams; p.ExStyle |= 0x80000 | 0x8000000 | 0x80; return p; } }
        protected override bool ShowWithoutActivation { get { return true; } }
        public PhoneFrame() { FormBorderStyle = FormBorderStyle.None; ShowInTaskbar = false; }
        int Grip {
            get {
                int w = hitPicture != null ? hitPicture.Width : ClientSize.Width;
                int h = hitPicture != null ? hitPicture.Height : ClientSize.Height;
                return Math.Max(8, Math.Min(w, h) / 28);
            }
        }
        int AlphaAt(Point client) {
            if (hitPicture == null || client.X < 0 || client.Y < 0 || client.X >= hitPicture.Width || client.Y >= hitPicture.Height) return 0;
            return hitPicture.GetPixel(client.X, client.Y).A;
        }
        int EdgeAtClient(Point client) {
            if (AlphaAt(client) < 16) return 0;
            // UpdateLayeredWindow changes the HWND size without updating WinForms ClientSize,
            // so the hit map, not ClientRectangle, is the painted frame size.
            Rectangle area = hitPicture != null ? new Rectangle(0, 0, hitPicture.Width, hitPicture.Height) : ClientRectangle;
            return EdgeAt(area, client, Grip);
        }
        static Point ClientFromLParam(IntPtr lParam) {
            int lp = lParam.ToInt32();
            return new Point((short)(lp & 0xFFFF), (short)((lp >> 16) & 0xFFFF));
        }
        protected override void WndProc(ref Message m) {
            // Layered UpdateLayeredWindow forms often skip WinForms mouse events, so resize is handled here.
            if (m.Msg == 0x84) {
                int lp = m.LParam.ToInt32();
                var screen = new Point((short)(lp & 0xFFFF), (short)((lp >> 16) & 0xFFFF));
                m.Result = (IntPtr)(EdgeAtClient(PointToClient(screen)) != 0 ? 1 : -1);
                return;
            }
            if (m.Msg == 0x20) {
                int edge = EdgeAtClient(PointToClient(Cursor.Position));
                if (edge != 0) { Cursor.Current = CursorFor(edge); m.Result = (IntPtr)1; return; }
            }
            if (m.Msg == 0x201) {
                Point client = ClientFromLParam(m.LParam);
                int edge = EdgeAtClient(client);
                if (edge != 0 && Owner != null) {
                    dragEdge = edge; dragMouse = PointToScreen(client); dragOwner = Owner.Bounds; Capture = true;
                    return;
                }
            }
            if (m.Msg == 0x200 && dragEdge != 0 && Owner != null) {
                ResizeFromDrag(Owner, dragEdge, dragOwner, dragMouse, PointToScreen(ClientFromLParam(m.LParam)));
                if (EdgeResize != null) EdgeResize(this, EventArgs.Empty);
                return;
            }
            if (m.Msg == 0x202 && dragEdge != 0) {
                dragEdge = 0; Capture = false;
                if (EdgeResize != null) EdgeResize(this, EventArgs.Empty);
                return;
            }
            base.WndProc(ref m);
        }
        protected override void Dispose(bool disposing) {
            if (disposing && hitPicture != null) { hitPicture.Dispose(); hitPicture = null; }
            base.Dispose(disposing);
        }
        [DllImport("user32.dll")] static extern int SetWindowRgn(IntPtr window, IntPtr region, bool redraw);

        public bool ClipScreen(IntPtr window, Rectangle screen) {
            if (hitPicture == null || screen.Width <= 0 || screen.Height <= 0 ||
                !new Rectangle(Point.Empty, hitPicture.Size).Contains(screen)) return false;

            // Clip the SDL window under opaque bezel pixels even if Windows raises SDL on focus.
            using (var path = new System.Drawing.Drawing2D.GraphicsPath()) {
                var data = hitPicture.LockBits(screen, ImageLockMode.ReadOnly, PixelFormat.Format32bppPArgb);
                try {
                    byte[] row = new byte[screen.Width * 4];
                    for (int y = 0; y < screen.Height; y++) {
                        Marshal.Copy(IntPtr.Add(data.Scan0, y * data.Stride), row, 0, row.Length);
                        int left = 0;
                        while (left < screen.Width) {
                            while (left < screen.Width && row[4 * left + 3] == 255) left++;
                            int right = left;
                            while (right < screen.Width && row[4 * right + 3] != 255) right++;
                            if (left < right) path.AddRectangle(new Rectangle(left, y, right - left, 1));
                            left = right;
                        }
                    }
                } finally { hitPicture.UnlockBits(data); }
                if (path.PointCount == 0) return false;

                int radius = Math.Max(4, (int)Math.Round(Math.Min(screen.Width, screen.Height) * 0.065));
                using (var outline = RoundedPath(new Rectangle(Point.Empty, screen.Size), radius))
                using (var region = new Region(path))
                using (var graphics = CreateGraphics()) {
                    region.Intersect(outline);
                    IntPtr handle = region.GetHrgn(graphics);
                    if (handle == IntPtr.Zero) return false;
                    if (SetWindowRgn(window, handle, true) != 0) return true;
                    DeleteObject(handle);
                    return false;
                }
            }
        }

        static void SetBacking(Control backing, Bitmap image) {
            // Cover the opening between opaque bezel pixels on every row, including resampled edges.
            using (var path = new System.Drawing.Drawing2D.GraphicsPath()) {
                var bounds = new Rectangle(Point.Empty, image.Size);
                var data = image.LockBits(bounds, ImageLockMode.ReadOnly, PixelFormat.Format32bppPArgb);
                try {
                    var row = new byte[image.Width * 4];
                    for (int y = 0; y < image.Height; y++) {
                        Marshal.Copy(IntPtr.Add(data.Scan0, y * data.Stride), row, 0, row.Length);
                        int left = 0, right = image.Width - 1;
                        while (left < right && row[left * 4 + 3] != 255) left++;
                        while (right > left && row[right * 4 + 3] != 255) right--;
                        if (right > left) path.AddRectangle(new Rectangle(left, y, right - left + 1, 1));
                    }
                } finally { image.UnlockBits(data); }
                var previous = backing.Region;
                backing.Bounds = bounds;
                backing.Region = new Region(path);
                if (previous != null) previous.Dispose();
                backing.Refresh();
            }
        }

        public void PaintFrame(Bitmap source, Rectangle bounds, int angle, Control backing) {
            if (bounds.Width < 1 || bounds.Height < 1) return;
            if (paintedWidth == bounds.Width && paintedHeight == bounds.Height && paintedAngle == angle && paintedSource == source) {
                if (!Visible) Show();
                // Same picture: move only when the window actually moved, otherwise just keep it on top.
                uint flags = (paintedX == bounds.X && paintedY == bounds.Y) ? 0x0013u : 0x4010u;
                SetWindowPos(Handle, IntPtr.Zero, bounds.X, bounds.Y, bounds.Width, bounds.Height, flags);
                paintedX = bounds.X; paintedY = bounds.Y;
                if (Bounds != bounds) Bounds = bounds;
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
                SetBacking(backing, picture);
                IntPtr screen = GetDC(IntPtr.Zero), memory = CreateCompatibleDC(screen), bitmap = picture.GetHbitmap(Color.FromArgb(0)), old = SelectObject(memory, bitmap);
                try {
                    var position = new POINT(bounds.X, bounds.Y); var size = new SIZE(bounds.Width, bounds.Height); var origin = new POINT(0, 0);
                    var blend = new BLENDFUNCTION { Op = 0, Alpha = 255, Format = 1 };
                    if (!UpdateLayeredWindow(Handle, screen, ref position, ref size, memory, ref origin, 0, ref blend, 2)) throw new System.ComponentModel.Win32Exception();
                } finally { SelectObject(memory, old); DeleteObject(bitmap); DeleteDC(memory); ReleaseDC(IntPtr.Zero, screen); }
                if (hitPicture != null) hitPicture.Dispose();
                hitPicture = (Bitmap)picture.Clone();
            }
            if (!Visible) Show();
            paintedWidth = bounds.Width; paintedHeight = bounds.Height; paintedAngle = angle; paintedSource = source;
            paintedX = bounds.X; paintedY = bounds.Y;
            if (Bounds != bounds) Bounds = bounds;
            SetWindowPos(Handle, IntPtr.Zero, bounds.X, bounds.Y, bounds.Width, bounds.Height, 0x4010);
        }
    }
    // Keeps the frame above QEMU. Raising QEMU first, even for one frame, flashes square corners.
    public sealed class FrameOrder : IDisposable {
        public IntPtr Shell, Phone, Frame;
        public bool MenuOpen;
        delegate void WinEventDelegate(IntPtr hook, uint type, IntPtr hwnd, int idObject, int idChild, uint thread, uint time);
        [DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr module, WinEventDelegate callback, uint process, uint thread, uint flags);
        [DllImport("user32.dll")] static extern bool UnhookWinEvent(IntPtr hook);
        [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);
        [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr window, uint cmd);
        IntPtr foregroundHook, focusHook;
        WinEventDelegate keepAlive;
        public void Start() {
            keepAlive = OnEvent;
            foregroundHook = SetWinEventHook(3, 3, IntPtr.Zero, keepAlive, 0, 0, 0);
            focusHook = SetWinEventHook(0x8005, 0x8005, IntPtr.Zero, keepAlive, 0, 0, 0);
        }
        void OnEvent(IntPtr hook, uint type, IntPtr hwnd, int idObject, int idChild, uint thread, uint time) {
            if (idObject != 0) return;
            if (hwnd == Phone || hwnd == Shell || hwnd == Frame) Restack();
        }
        public void Restack() {
            if (MenuOpen || Phone == IntPtr.Zero || Frame == IntPtr.Zero) return;
            if (GetWindow(Phone, 3) == Frame) return;
            uint flags = 0x001Bu;
            SetWindowPos(Frame, IntPtr.Zero, 0, 0, 0, 0, flags);
            SetWindowPos(Phone, Frame, 0, 0, 0, 0, flags);
        }
        public void Dispose() {
            if (foregroundHook != IntPtr.Zero) { UnhookWinEvent(foregroundHook); foregroundHook = IntPtr.Zero; }
            if (focusHook != IntPtr.Zero) { UnhookWinEvent(focusHook); focusHook = IntPtr.Zero; }
        }
    }
    // All connect/read/write/wait/close operations belong to background threads.
    public sealed class WindowControl : IDisposable {
        [DllImport("user32.dll", EntryPoint = "PostMessageW")]
        static extern bool PostMessage(IntPtr h, int m, IntPtr w, IntPtr l);
        static readonly char[] newlineChars = new char[] { '\r', '\n' };
        public readonly ConcurrentQueue<string> Replies = new ConcurrentQueue<string>();
        sealed class Request { public string Line; public int Generation; }
        readonly ConcurrentQueue<Request> outgoing = new ConcurrentQueue<Request>();
        volatile int generation;
        readonly AutoResetEvent wake = new AutoResetEvent(false);
        readonly int port;
        volatile bool stopped, connected;
        long notifyHwnd;
        int notifyMsg;
        public WindowControl(int port) {
            this.port = port;
            new Thread(Run) { IsBackground = true, Name = "vphone control" }.Start();
        }
        public void SetNotify(IntPtr hwnd, int msg) {
            notifyMsg = msg;
            Interlocked.Exchange(ref notifyHwnd, hwnd.ToInt64());
        }
        void EnqueueReply(string line) {
            Replies.Enqueue(line);
            long h = Interlocked.Read(ref notifyHwnd);
            if (h != 0) PostMessage(new IntPtr(h), notifyMsg, IntPtr.Zero, IntPtr.Zero);
        }
        public bool Send(string line, int expectedGeneration) {
            if (!connected || stopped || generation != expectedGeneration || line.IndexOfAny(newlineChars) >= 0) return false;
            outgoing.Enqueue(new Request { Line = line, Generation = expectedGeneration });
            try { wake.Set(); } catch (ObjectDisposedException) { return false; }
            return true;
        }
        public void Dispose() { if (stopped) return; stopped = true; Interlocked.Exchange(ref notifyHwnd, 0); wake.Set(); } // Never join on the UI thread.
        void Run() {
            while (!stopped) {
                using (var client = new TcpClient()) {
                    Thread reader = null;
                    try {
                        client.Connect(IPAddress.Loopback, port);
                        client.NoDelay = true;
                        var stream = client.GetStream(); stream.WriteTimeout = 1000;
                        generation++; connected = true; EnqueueReply("connected " + generation);
                        reader = new Thread(() => {
                            try {
                                // Bound incoming lines; read in chunks and decode UTF-8 only once a full line arrives.
                                byte[] chunk = new byte[4096];
                                byte[] lineBuf = new byte[256];
                                int lineLen = 0;
                                bool overflow = false;
                                while (!stopped && !overflow) {
                                    int n = stream.Read(chunk, 0, chunk.Length);
                                    if (n <= 0) break;
                                    int pos = 0;
                                    while (pos < n) {
                                        int nl = Array.IndexOf(chunk, (byte)10, pos, n - pos);
                                        if (nl >= 0) {
                                            int part = nl - pos;
                                            if (lineLen + part > 65536) { overflow = true; break; }
                                            string decoded;
                                            if (lineLen == 0) {
                                                int end = part > 0 && chunk[nl - 1] == 13 ? part - 1 : part;
                                                decoded = Encoding.UTF8.GetString(chunk, pos, end);
                                            } else {
                                                if (part > 0) {
                                                    if (lineLen + part > lineBuf.Length) {
                                                        int cap = lineBuf.Length;
                                                        while (cap < lineLen + part) cap = Math.Min(65536, cap * 2);
                                                        Array.Resize(ref lineBuf, cap);
                                                    }
                                                    Buffer.BlockCopy(chunk, pos, lineBuf, lineLen, part);
                                                    lineLen += part;
                                                }
                                                int end = lineLen;
                                                while (end > 0 && lineBuf[end - 1] == 13) end--;
                                                decoded = Encoding.UTF8.GetString(lineBuf, 0, end);
                                                lineLen = 0;
                                            }
                                            EnqueueReply(decoded.TrimEnd('\r'));
                                            pos = nl + 1;
                                        } else {
                                            int part = n - pos;
                                            if (lineLen + part > 65536) { overflow = true; break; }
                                            if (lineLen + part > lineBuf.Length) {
                                                int cap = lineBuf.Length;
                                                while (cap < lineLen + part) cap = Math.Min(65536, cap * 2);
                                                Array.Resize(ref lineBuf, cap);
                                            }
                                            Buffer.BlockCopy(chunk, pos, lineBuf, lineLen, part);
                                            lineLen += part;
                                            pos = n;
                                        }
                                    }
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
                            if (stopped || !connected) break;
                            wake.WaitOne();
                        }
                    } catch { } finally {
                        connected = false; client.Close();
                        if (reader != null) reader.Join();
                        Request ignored; while (outgoing.TryDequeue(out ignored)) { }
                        EnqueueReply("disconnected");
                    }
                }
                if (!stopped) wake.WaitOne(500);
            }
            wake.Dispose();
        }
    }
}
