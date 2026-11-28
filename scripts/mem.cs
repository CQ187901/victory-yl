using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;

public static class Mem
{
    [StructLayout(LayoutKind.Sequential)]
    public struct MBI
    {
        public ulong BaseAddress;
        public ulong AllocationBase;
        public uint AllocationProtect;
        public uint __pad1;
        public ulong RegionSize;
        public uint State;
        public uint Protect;
        public uint Type;
        public uint __pad2;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern IntPtr OpenProcess(uint access, bool inherit, int pid);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool ReadProcessMemory(IntPtr h, IntPtr at, IntPtr buf, IntPtr len, out IntPtr read);
    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool WriteProcessMemory(IntPtr h, IntPtr at, IntPtr buf, IntPtr len, out IntPtr wrote);
    [DllImport("kernel32.dll")]
    static extern int VirtualQueryEx(IntPtr h, IntPtr at, out MBI mbi, IntPtr len);

    static IntPtr H;

    public static string Open(int pid)
    {
        H = OpenProcess(0x0020 | 0x0008 | 0x0010, false, pid);
        return H == IntPtr.Zero ? "open failed " + Marshal.GetLastWin32Error() : "ok";
    }

    public static byte[] Read(ulong at, int len)
    {
        byte[] r = new byte[len];
        IntPtr buf = Marshal.AllocHGlobal(len);
        try
        {
            IntPtr got;
            if (!ReadProcessMemory(H, (IntPtr)(long)at, buf, (IntPtr)len, out got)) return null;
            int n = (int)got;
            byte[] got2 = new byte[n];
            Marshal.Copy(buf, got2, 0, n);
            for (int i = 0; i < n; i++) r[i] = got2[i];
            return r;
        }
        finally { Marshal.FreeHGlobal(buf); }
    }

    public static string Write(ulong at, byte[] b)
    {
        IntPtr buf = Marshal.AllocHGlobal(b.Length);
        try
        {
            Marshal.Copy(b, 0, buf, b.Length);
            IntPtr wrote;
            if (!WriteProcessMemory(H, (IntPtr)(long)at, buf, (IntPtr)b.Length, out wrote)) return "write failed " + Marshal.GetLastWin32Error();
            return "wrote " + (int)wrote;
        }
        finally { Marshal.FreeHGlobal(buf); }
    }

    public static string WriteU32(ulong at, uint v)
    {
        byte[] b = BitConverter.GetBytes(v);
        return Write(at, b);
    }

    public static uint[] ReadU32s(ulong at, int count)
    {
        byte[] b = Read(at, count * 4);
        if (b == null) return null;
        uint[] v = new uint[count];
        for (int i = 0; i < count && i * 4 + 4 <= b.Length; i++) v[i] = BitConverter.ToUInt32(b, i * 4);
        return v;
    }

    // Committed, writable, non-guard regions: base,size,base,size...
    public static ulong[] Regions()
    {
        var list = new List<ulong>();
        ulong at = 0;
        MBI mbi;
        while (VirtualQueryEx(H, (IntPtr)(long)at, out mbi, (IntPtr)Marshal.SizeOf(typeof(MBI))) != 0)
        {
            if (mbi.State == 0x1000 && (mbi.Protect & 0x66) != 0 && (mbi.Protect & 0x100) == 0)
            {
                list.Add(mbi.BaseAddress);
                list.Add(mbi.RegionSize);
            }
            ulong next = mbi.BaseAddress + mbi.RegionSize;
            if (next <= at) break;
            at = next;
        }
        return list.ToArray();
    }

    public static unsafe string[] ScanRange(uint[] values, ulong lo, ulong hi)
    {
        var hits = new List<string>();
        const int CHUNK = 8 << 20;
        ulong[] rs = Regions();
        for (int ri = 0; ri + 1 < rs.Length; ri += 2)
        {
            ulong rbase = rs[ri];
            long size = (long)rs[ri + 1];
            ulong rend = rbase + (ulong)size;
            if (rend < lo || rbase > hi) continue;
            long off = 0;
            while (off < size)
            {
                int len = (int)Math.Min(CHUNK, size - off);
                byte[] b = Read(rbase + (ulong)off, len);
                if (b != null && b.Length >= 4)
                {
                    int n = b.Length;
                    fixed (byte* p = b)
                    {
                        uint* q = (uint*)p;
                        int count = n / 4;
                        for (int i = 0; i < count; i++)
                        {
                            uint v = q[i];
                            for (int k = 0; k < values.Length; k++)
                            {
                                if (v == values[k])
                                {
                                    hits.Add((rbase + (ulong)off + (ulong)(i * 4)) + ":" + v);
                                    break;
                                }
                            }
                        }
                    }
                }
                off += len;
            }
        }
        return hits.ToArray();
    }
    // Addresses holding a uint32 equal to any of `values`, as "addr:v" strings.
    public static unsafe string[] ScanU32(uint[] values)
    {
        var hits = new List<string>();
        const int CHUNK = 8 << 20;
        ulong[] rs = Regions();
        for (int ri = 0; ri + 1 < rs.Length; ri += 2)
        {
            ulong rbase = rs[ri];
            long size = (long)rs[ri + 1];
            long off = 0;
            while (off < size)
            {
                int len = (int)Math.Min(CHUNK, size - off);
                byte[] b = Read(rbase + (ulong)off, len);
                if (b != null && b.Length >= 4)
                {
                    int n = b.Length;
                    fixed (byte* p = b)
                    {
                        uint* q = (uint*)p;
                        int count = n / 4;
                        for (int i = 0; i < count; i++)
                        {
                            uint v = q[i];
                            for (int k = 0; k < values.Length; k++)
                            {
                                if (v == values[k])
                                {
                                    hits.Add((rbase + (ulong)off + (ulong)(i * 4)) + ":" + v);
                                    break;
                                }
                            }
                        }
                    }
                }
                off += len;
            }
        }
        return hits.ToArray();
    }
}
