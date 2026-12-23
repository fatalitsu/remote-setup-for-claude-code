using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using Microsoft.Win32;

// Builds a color-swapped icon from the Claude Desktop app installed on this PC.
// The result stays on this PC: the repository does not contain or redistribute Anthropic's artwork.
static class IconMaker
{
    const string Packages = @"Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages";

    public static byte[] FromInstalledClaude()
    {
        string assets = FindAssets();
        if (assets == null) return null;
        var images = new List<Bitmap>();
        try
        {
            foreach (int size in new[] { 16, 20, 24, 32, 40, 48, 64, 96, 256 })
            {
                string file = Path.Combine(assets, "Square44x44Logo.targetsize-" + size + ".png");
                if (File.Exists(file)) images.Add(Swap(file));
            }
            return images.Count == 0 ? null : ToIco(images);
        }
        finally { foreach (Bitmap b in images) b.Dispose(); }
    }

    static string FindAssets()
    {
        using (RegistryKey root = Registry.CurrentUser.OpenSubKey(Packages))
        {
            if (root == null) return null;
            foreach (string name in root.GetSubKeyNames())
            {
                if (!name.StartsWith("Claude_", StringComparison.OrdinalIgnoreCase)) continue;
                using (RegistryKey key = root.OpenSubKey(name))
                {
                    string dir = key.GetValue("PackageRootFolder") as string;
                    if (dir != null && Directory.Exists(Path.Combine(dir, "assets"))) return Path.Combine(dir, "assets");
                }
            }
        }
        return null;
    }

    // Orange background with a white mark becomes a cream background with an orange mark.
    static Bitmap Swap(string file)
    {
        using (var source = new Bitmap(file))
        {
            var result = new Bitmap(source.Width, source.Height, PixelFormat.Format32bppArgb);
            for (int y = 0; y < source.Height; y++)
                for (int x = 0; x < source.Width; x++)
                {
                    Color c = source.GetPixel(x, y);
                    double mark = Math.Max(0, Math.Min(1, (c.B - 105) / 115.0));
                    result.SetPixel(x, y, Color.FromArgb(c.A, Mix(250, 217, mark), Mix(245, 105, mark), Mix(238, 72, mark)));
                }
            return result;
        }
    }

    static int Mix(double a, double b, double t) { return (int)Math.Round(a + (b - a) * t); }

    static byte[] ToIco(List<Bitmap> images)
    {
        var data = new List<byte[]>();
        foreach (Bitmap b in images)
        {
            if (b.Width < 256) { data.Add(ToDib(b)); continue; }
            using (var png = new MemoryStream()) { b.Save(png, ImageFormat.Png); data.Add(png.ToArray()); }
        }
        var ico = new MemoryStream();
        var w = new BinaryWriter(ico);
        w.Write((short)0); w.Write((short)1); w.Write((short)images.Count);
        int offset = 6 + 16 * images.Count;
        for (int i = 0; i < images.Count; i++)
        {
            byte size = (byte)(images[i].Width >= 256 ? 0 : images[i].Width);
            w.Write(size); w.Write(size); w.Write((short)0); w.Write((short)1); w.Write((short)32);
            w.Write(data[i].Length); w.Write(offset);
            offset += data[i].Length;
        }
        foreach (byte[] d in data) w.Write(d);
        w.Flush();
        return ico.ToArray();
    }

    static byte[] ToDib(Bitmap b)
    {
        int n = b.Width, stride = (n + 31) / 32 * 4;
        var dib = new MemoryStream();
        var w = new BinaryWriter(dib);
        w.Write(40); w.Write(n); w.Write(n * 2); w.Write((short)1); w.Write((short)32); w.Write(0);
        w.Write(n * n * 4 + stride * n); w.Write(0L); w.Write(0L);
        for (int y = n - 1; y >= 0; y--)
            for (int x = 0; x < n; x++) w.Write(b.GetPixel(x, y).ToArgb());
        for (int y = n - 1; y >= 0; y--)
        {
            var row = new byte[stride];
            for (int x = 0; x < n; x++) if (b.GetPixel(x, y).A == 0) row[x / 8] |= (byte)(0x80 >> (x % 8));
            w.Write(row);
        }
        w.Flush();
        return dib.ToArray();
    }
}
