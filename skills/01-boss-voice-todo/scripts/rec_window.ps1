<#
.SYNOPSIS
  录音小窗：只录「电脑正在播放的声音」（不录麦克风），带可见的小窗口。零安装：只用 Windows 自带的 PowerShell 5.1 + .NET。

.DESCRIPTION
  原理：Windows WASAPI 回环（loopback）采集默认播放设备的混音数字信号；本脚本运行时把内嵌的 C# 源码用系统自带的编译器编译
  一次（Add-Type），不带任何 exe/dll。窗口置顶：红点 + 计时 + 实时音量条 + 大按钮「停止并保存」。
  输出 16kHz 单声道 16bit wav（语音转写够用，30 分钟约 55 MB），文件名「<前缀>_年月日_时分秒.wav」，存到 -OutDir。

  停止方式：点按钮 / 直接关窗口（照样保存）/ 出声后连续静音 N 秒自动停 / 保存目录里新建 STOP 空文件 / 最长 30 分钟。
  结果文件（给 AI 读）：-ResultFile（默认 <OutDir>\_result.txt），内容是 KEY=VALUE 行：
      录音中：STATE=RECORDING  PID=…  DEVICE=…
      结束后：STATE=DONE  RESULT=OK|NO_SOUND|ERROR  PATH=…  SECONDS=…  REASON=silence|user|window_closed|stop_file|max|wait_timeout
  退出码：0 已保存 / 2 没录到声音（没生成文件）/ 3 出错 / 4 已有一个录音小窗开着。

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File rec_window.ps1 -OutDir "D:\工作\录音" -Name 微信语音
  powershell -NoProfile -ExecutionPolicy Bypass -File rec_window.ps1 -ListDevices      # 看有哪些播放设备
  powershell -NoProfile -ExecutionPolicy Bypass -File rec_window.ps1 -Probe            # 1.5 秒自检：能不能打开回环、有没有声音
#>
param(
    [string]$OutDir = '',
    [string]$Name = '录音',
    [double]$SilenceSeconds = 10,
    [double]$MaxMinutes = 30,
    [double]$WaitSeconds = 600,
    [double]$ThresholdDb = -50,
    [int]$AutoCloseSeconds = 5,
    [string]$ResultFile = '',
    [string]$StopFile = '',
    [string]$Device = '',
    [switch]$NoDialog,
    [switch]$Probe,
    [switch]$ListDevices
)

$ErrorActionPreference = 'Stop'
if (-not $OutDir) { $OutDir = Join-Path ([Environment]::GetFolderPath('MyDocuments')) '录音' }
$OutDir = [IO.Path]::GetFullPath($OutDir)
if (-not $ResultFile) { $ResultFile = Join-Path $OutDir '_result.txt' }
if (-not $StopFile) { $StopFile = Join-Path $OutDir 'STOP' }

$ErrorLog = Join-Path ([IO.Path]::GetDirectoryName($ResultFile)) '_error.log'

# 出错时：给人看的提示用大白话；技术细节只写进日志文件，结果文件里也只放大白话 + 日志路径
function Report-Failure([string]$what, [string]$detail) {
    $plain = "录音小窗没能启动（$what）。请把这个提示截图发给我们，我们来处理。"
    try {
        [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($ErrorLog)) | Out-Null
        $log = "时间: " + (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + "`r`n环节: $what`r`nPowerShell: " + $PSVersionTable.PSVersion + "`r`n系统: " + [Environment]::OSVersion.VersionString + "`r`n`r`n技术细节:`r`n$detail`r`n"
        [IO.File]::AppendAllText($ErrorLog, $log + "`r`n----`r`n", (New-Object Text.UTF8Encoding($false)))
    } catch {}
    try {
        [IO.File]::WriteAllText($ResultFile, "STATE=DONE`r`nRESULT=ERROR`r`nMESSAGE=$plain`r`nDETAIL_FILE=$ErrorLog`r`nPID=$PID`r`n", (New-Object Text.UTF8Encoding($false)))
    } catch {}
    if ($Probe -or $ListDevices -or $NoDialog) { Write-Output "ERROR: $plain"; return }   # 自检/列设备/-NoDialog（测试用）不弹模态框，只写日志和结果文件
    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        $owner = New-Object Windows.Forms.Form -Property @{ TopMost = $true; ShowInTaskbar = $false; StartPosition = 'CenterScreen'; Size = (New-Object System.Drawing.Size 1, 1) }
        $owner.Show()
        [void][Windows.Forms.MessageBox]::Show($owner,"$plain`r`n`r`n（技术信息已保存在：$ErrorLog）", '录音小窗', 'OK', 'Warning')
    } catch {}
}

$source = @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Drawing;
using System.Globalization;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using System.Windows.Forms;

namespace RecWin
{
    // ======================================================================
    //  参数
    // ======================================================================
    public class Options
    {
        public string OutDir = "";
        public string Name = "录音";
        public double SilenceSeconds = 10;
        public double MaxMinutes = 30;
        public double WaitSeconds = 600;
        public double ThresholdDb = -50;
        public int AutoCloseSeconds = 5;
        public string ResultFile = "";
        public string StopFile = "";
        public string ErrorLog = "";
        public string Device = "";
        public bool NoDialog;      // 测试用：出错时不弹模态框，只写日志和结果文件
        public bool Probe;
        public bool ListDevices;
    }

    class RecException : Exception
    {
        public RecException(string m) : base(m) { }
    }

    // ======================================================================
    //  Windows 音频 COM 接口（WASAPI）
    // ======================================================================
    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    class MMDeviceEnumeratorCom { }

    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator
    {
        [PreserveSig] int EnumAudioEndpoints(int dataFlow, int stateMask, out IMMDeviceCollection devices);
        [PreserveSig] int GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
        [PreserveSig] int GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IMMDevice device);
        [PreserveSig] int RegisterEndpointNotificationCallback(IntPtr client);
        [PreserveSig] int UnregisterEndpointNotificationCallback(IntPtr client);
    }

    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceCollection
    {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int Item(int index, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice
    {
        [PreserveSig] int Activate(ref Guid iid, int clsCtx, IntPtr activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
        [PreserveSig] int OpenPropertyStore(int access, out IPropertyStore props);
        [PreserveSig] int GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
        [PreserveSig] int GetState(out int state);
    }

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPropertyStore
    {
        [PreserveSig] int GetCount(out int count);
        [PreserveSig] int GetAt(int index, out PropertyKey key);
        [PreserveSig] int GetValue(ref PropertyKey key, out PropVariant value);
        [PreserveSig] int SetValue(ref PropertyKey key, ref PropVariant value);
        [PreserveSig] int Commit();
    }

    [StructLayout(LayoutKind.Sequential)]
    struct PropertyKey { public Guid fmtid; public int pid; }

    [StructLayout(LayoutKind.Sequential)]
    struct PropVariant { public ushort vt; public ushort r1; public ushort r2; public ushort r3; public IntPtr p; public IntPtr p2; }

    [ComImport, Guid("1CB9AD4C-DBFA-4C32-B178-C2F568A703B2"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioClient
    {
        [PreserveSig] int Initialize(int shareMode, int streamFlags, long hnsBufferDuration, long hnsPeriodicity, IntPtr pFormat, IntPtr audioSessionGuid);
        [PreserveSig] int GetBufferSize(out uint bufferFrameCount);
        [PreserveSig] int GetStreamLatency(out long latency);
        [PreserveSig] int GetCurrentPadding(out uint padding);
        [PreserveSig] int IsFormatSupported(int shareMode, IntPtr pFormat, out IntPtr closestMatch);
        [PreserveSig] int GetMixFormat(out IntPtr deviceFormat);
        [PreserveSig] int GetDevicePeriod(out long defaultDevicePeriod, out long minimumDevicePeriod);
        [PreserveSig] int Start();
        [PreserveSig] int Stop();
        [PreserveSig] int Reset();
        [PreserveSig] int SetEventHandle(IntPtr eventHandle);
        [PreserveSig] int GetService(ref Guid interfaceId, [MarshalAs(UnmanagedType.IUnknown)] out object interfacePointer);
    }

    [ComImport, Guid("C8ADBD64-E71E-48A0-A4DE-185C395CD317"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioCaptureClient
    {
        [PreserveSig] int GetBuffer(out IntPtr dataBuffer, out int numFramesToRead, out int bufferFlags, out long devicePosition, out long qpcPosition);
        [PreserveSig] int ReleaseBuffer(int numFramesRead);
        [PreserveSig] int GetNextPacketSize(out int numFramesInNextPacket);
    }

    static class Native
    {
        [DllImport("ole32.dll")] public static extern int PropVariantClear(ref PropVariant pv);
        [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();

        public static readonly Guid IID_IAudioClient = new Guid("1CB9AD4C-DBFA-4C32-B178-C2F568A703B2");
        public static readonly Guid IID_IAudioCaptureClient = new Guid("C8ADBD64-E71E-48A0-A4DE-185C395CD317");
        public static readonly Guid PKEY_FriendlyName_Fmtid = new Guid("A45C254E-DF1C-4EFD-8020-67D146A850E0");

        public static string Explain(int hr)
        {
            uint u = unchecked((uint)hr);
            switch (u)
            {
                case 0x80070490: return "找不到可用的播放设备（电脑没有喇叭/耳机，或系统里没选好默认输出设备）";
                case 0x88890004: return "播放设备被拔掉或断开了";
                case 0x8889000A: return "播放设备正被别的软件独占，录不了";
                case 0x88890008: return "这个播放设备的声音格式不被支持";
                case 0x80070005: return "系统不允许访问音频设备（权限被拦了）";
                default: return "系统错误码 0x" + u.ToString("X8");
            }
        }

        public static void Check(int hr, string what)
        {
            if (hr < 0) throw new RecException(what + "失败：" + Explain(hr));
        }

        public static string FriendlyName(IMMDevice dev)
        {
            IPropertyStore ps = null;
            try
            {
                if (dev.OpenPropertyStore(0, out ps) < 0) return "";
                PropertyKey key = new PropertyKey();
                key.fmtid = PKEY_FriendlyName_Fmtid;
                key.pid = 14;
                PropVariant pv;
                if (ps.GetValue(ref key, out pv) < 0) return "";
                string s = (pv.vt == 31 && pv.p != IntPtr.Zero) ? Marshal.PtrToStringUni(pv.p) : "";
                PropVariantClear(ref pv);
                return s ?? "";
            }
            catch { return ""; }
            finally { if (ps != null) Marshal.ReleaseComObject(ps); }
        }

        public static string DeviceId(IMMDevice dev)
        {
            string id;
            if (dev.GetId(out id) < 0) return "";
            return id ?? "";
        }
    }

    // ======================================================================
    //  流式重采样：任意采样率（44.1k/48k/96k…）单声道 → 16k。加窗 sinc 低通插值，块间连续。
    // ======================================================================
    class Resampler
    {
        const int S = 256;                 // 核函数查表精度（每个采样点 256 档）
        readonly bool pass;
        readonly double ratio;             // 每输出 1 个点要走过多少个输入点
        readonly int halfW;
        readonly float[] table;
        float[] buf = new float[16384];
        int bufLen;
        long bufStart;                     // buf[0] 对应的绝对输入下标
        long outIndex;

        public Resampler(int rin, int rout)
        {
            pass = (rin == rout);
            ratio = (double)rin / rout;
            if (pass) return;
            double fcs = Math.Min(0.45 * rout / rin, 0.45);  // 截止 7.2 kHz（相对输入采样率）
            halfW = (int)Math.Ceiling(6.0 / fcs);            // 单侧约 12 个过零点
            table = new float[2 * halfW * S + 2];
            for (int j = 0; j < table.Length; j++)
            {
                double d = (j - halfW * S) / (double)S;
                double k = (Math.Abs(d) < 1e-9) ? 2 * fcs : Math.Sin(2 * Math.PI * fcs * d) / (Math.PI * d);
                double u = d / halfW;
                double w = 0.42 + 0.5 * Math.Cos(Math.PI * u) + 0.08 * Math.Cos(2 * Math.PI * u);
                table[j] = (float)(k * w);
            }
        }

        public float[] Process(float[] x, int n)
        {
            if (pass)
            {
                float[] same = new float[n];
                Array.Copy(x, same, n);
                return same;
            }
            if (bufLen + n > buf.Length)
            {
                float[] nb = new float[Math.Max(buf.Length * 2, bufLen + n)];
                Array.Copy(buf, nb, bufLen);
                buf = nb;
            }
            Array.Copy(x, 0, buf, bufLen, n);
            bufLen += n;

            long end = bufStart + bufLen;
            int est = (int)Math.Max(0, ((end - halfW) - outIndex * ratio) / ratio) + 2;
            float[] outp = new float[est];
            int m = 0;
            while (true)
            {
                double t = outIndex * ratio;
                if (t + halfW >= end) break;
                long i0 = (long)Math.Ceiling(t - halfW);
                long i1 = (long)Math.Floor(t + halfW);
                double acc = 0, wsum = 0;
                for (long i = i0; i <= i1; i++)
                {
                    double p = (i - t + halfW) * S;
                    int j = (int)p;
                    if (j < 0) j = 0;
                    if (j > table.Length - 2) j = table.Length - 2;
                    float fr = (float)(p - j);
                    float k = table[j] + fr * (table[j + 1] - table[j]);
                    float s = (i < 0) ? 0f : buf[(int)(i - bufStart)];
                    acc += k * s;
                    wsum += k;
                }
                if (m >= outp.Length) Array.Resize(ref outp, outp.Length + 16);
                outp[m++] = (float)(wsum != 0 ? acc / wsum : 0);
                outIndex++;
            }
            if (m != outp.Length) Array.Resize(ref outp, m);

            long keepFrom = (long)Math.Floor(outIndex * ratio - halfW) - 1;
            if (keepFrom - bufStart > 8192)
            {
                int drop = (int)(keepFrom - bufStart);
                Array.Copy(buf, drop, buf, 0, bufLen - drop);
                bufLen -= drop;
                bufStart += drop;
            }
            return outp;
        }
    }

    // ======================================================================
    //  WAV 写入：16k 单声道 16bit。每 2 秒回填文件头——窗口被强杀，已录部分也能播放
    // ======================================================================
    class WavWriter
    {
        FileStream f;
        int rate;
        long nbytes;
        long lastPatch = Environment.TickCount;
        public long Samples { get { return nbytes / 2; } }

        public WavWriter(string path, int rate)
        {
            this.rate = rate;
            f = new FileStream(path, FileMode.Create, FileAccess.ReadWrite, FileShare.ReadWrite);
            WriteHeader();
        }

        void WriteHeader()
        {
            long pos = f.Position;
            f.Seek(0, SeekOrigin.Begin);
            BinaryWriter w = new BinaryWriter(f, Encoding.ASCII);
            w.Write(Encoding.ASCII.GetBytes("RIFF"));
            w.Write((int)(36 + nbytes));
            w.Write(Encoding.ASCII.GetBytes("WAVE"));
            w.Write(Encoding.ASCII.GetBytes("fmt "));
            w.Write((int)16);
            w.Write((short)1);
            w.Write((short)1);
            w.Write((int)rate);
            w.Write((int)(rate * 2));
            w.Write((short)2);
            w.Write((short)16);
            w.Write(Encoding.ASCII.GetBytes("data"));
            w.Write((int)nbytes);
            w.Flush();
            f.Seek(pos, SeekOrigin.Begin);
        }

        public void Write(float[] a, int n)
        {
            byte[] b = new byte[n * 2];
            for (int i = 0; i < n; i++)
            {
                float v = a[i];
                if (v > 1f) v = 1f; else if (v < -1f) v = -1f;
                short s = (short)Math.Round(v * 32767f);
                b[2 * i] = (byte)(s & 0xFF);
                b[2 * i + 1] = (byte)((s >> 8) & 0xFF);
            }
            f.Write(b, 0, b.Length);
            nbytes += b.Length;
            if (Environment.TickCount - lastPatch >= 2000)
            {
                WriteHeader();
                f.Flush();
                lastPatch = Environment.TickCount;
            }
        }

        // keepSamples：只保留前面这么多个采样点（用来裁掉结尾多余的静音）
        public void Close(long keepSamples)
        {
            if (keepSamples >= 0 && keepSamples * 2 < nbytes)
            {
                nbytes = keepSamples * 2;
                f.SetLength(44 + nbytes);
            }
            WriteHeader();
            f.Flush();
            f.Close();
        }
    }

    // ======================================================================
    //  录音引擎（独立线程）：回环采集 → 单声道 → 16k → 写盘 + 自动停止判断
    // ======================================================================
    class Recorder
    {
        public const int OutRate = 16000;
        readonly Options opt;
        Thread th;
        readonly ManualResetEvent opened = new ManualResetEvent(false);
        readonly Stopwatch sw = new Stopwatch();

        // —— 给界面读的状态 ——
        public volatile int State;            // 0 启动中 1 录音中 2 收尾中 3 已结束
        public volatile bool Heard;           // 已经听到过声音（文件已开始写）
        public volatile bool Armed;           // 累计有声 ≥3 秒后，才启用「静音自动停」
        public string DeviceName = "";
        public string FormatText = "";
        public string Error;
        public string SavedPath;
        public double SavedSeconds;
        public string Reason = "";
        public double FinalElapsed;
        public double TLastSound;
        public Action<Recorder> Finished;
        public double ProbePeakDb = -120;

        volatile string stopReason;
        readonly object lv = new object();
        float levelPeak;

        public Recorder(Options o) { opt = o; }

        public double Elapsed { get { return State >= 3 ? FinalElapsed : sw.Elapsed.TotalSeconds; } }

        public float ReadLevel()
        {
            lock (lv) { float v = levelPeak; levelPeak = 0; return v; }
        }

        public void Start()
        {
            th = new Thread(Loop);
            th.IsBackground = true;
            th.Priority = ThreadPriority.AboveNormal;
            th.Start();
            opened.WaitOne(8000);
        }

        public void RequestStop(string reason)
        {
            if (stopReason == null) stopReason = reason;
        }

        public bool WaitDone(int ms) { return th == null || th.Join(ms); }

        // —— 设备枚举 ——
        public static List<string[]> ListRenderDevices()
        {
            List<string[]> res = new List<string[]>();
            IMMDeviceEnumerator en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
            string defId = "";
            IMMDevice dd;
            if (en.GetDefaultAudioEndpoint(0, 1, out dd) >= 0) { defId = Native.DeviceId(dd); Marshal.ReleaseComObject(dd); }
            IMMDeviceCollection col;
            if (en.EnumAudioEndpoints(0, 1, out col) >= 0)
            {
                int cnt; col.GetCount(out cnt);
                for (int i = 0; i < cnt; i++)
                {
                    IMMDevice d;
                    if (col.Item(i, out d) < 0) continue;
                    string id = Native.DeviceId(d);
                    res.Add(new string[] { Native.FriendlyName(d), (id == defId) ? "default" : "", id });
                    Marshal.ReleaseComObject(d);
                }
                Marshal.ReleaseComObject(col);
            }
            Marshal.ReleaseComObject(en);
            return res;
        }

        static IMMDevice PickDevice(IMMDeviceEnumerator en, string hint)
        {
            IMMDevice dev;
            if (string.IsNullOrEmpty(hint))
            {
                Native.Check(en.GetDefaultAudioEndpoint(0, 1, out dev), "找默认播放设备");
                return dev;
            }
            IMMDeviceCollection col;
            Native.Check(en.EnumAudioEndpoints(0, 1, out col), "列出播放设备");
            int cnt; col.GetCount(out cnt);
            for (int i = 0; i < cnt; i++)
            {
                IMMDevice d;
                if (col.Item(i, out d) < 0) continue;
                string nm = Native.FriendlyName(d);
                if (nm.IndexOf(hint, StringComparison.OrdinalIgnoreCase) >= 0) return d;
                Marshal.ReleaseComObject(d);
            }
            throw new RecException("找不到名字里带「" + hint + "」的播放设备");
        }

        // —— 采集线程 ——
        int rate, channels, bits;
        bool isFloat;
        int blockSize;
        Resampler rs;
        float[] blk;
        int blkN;
        long srcTotal;
        bool haveBase;
        double baseOffset;

        WavWriter wav;
        string outPath;
        readonly Queue<float[]> preroll = new Queue<float[]>();
        bool started;
        double tFirst;
        double loudSeconds;
        long lastLoudEnd;      // 最后一个有声块结束时，文件里已有的采样点数

        void Loop()
        {
            IMMDeviceEnumerator en = null;
            IMMDevice dev = null;
            IAudioClient client = null;
            IAudioCaptureClient cap = null;
            IntPtr pf = IntPtr.Zero;
            bool running = false;
            try
            {
                en = (IMMDeviceEnumerator)new MMDeviceEnumeratorCom();
                dev = PickDevice(en, opt.Device);
                DeviceName = Native.FriendlyName(dev);
                object o;
                Guid iidClient = Native.IID_IAudioClient;
                Native.Check(dev.Activate(ref iidClient, 23, IntPtr.Zero, out o), "打开播放设备");
                client = (IAudioClient)o;
                Native.Check(client.GetMixFormat(out pf), "读取声音格式");
                short tag = Marshal.ReadInt16(pf, 0);
                channels = Marshal.ReadInt16(pf, 2);
                rate = Marshal.ReadInt32(pf, 4);
                bits = Marshal.ReadInt16(pf, 14);
                isFloat = (tag == 3);
                if (tag == unchecked((short)0xFFFE))
                {
                    byte[] g = new byte[16];
                    Marshal.Copy(new IntPtr(pf.ToInt64() + 24), g, 0, 16);
                    isFloat = (new Guid(g) == new Guid("00000003-0000-0010-8000-00AA00389B71"));
                }
                if (channels < 1 || rate < 8000) throw new RecException("读到的声音格式不正常（" + rate + " Hz / " + channels + " 声道）");
                if (!(isFloat && bits == 32) && bits != 16 && bits != 24 && bits != 32)
                    throw new RecException("这个播放设备的声音格式（" + bits + " 位）暂不支持");
                FormatText = rate + " Hz / " + channels + " 声道 / " + bits + (isFloat ? " 位浮点" : " 位整数");
                // AUDCLNT_SHAREMODE_SHARED=0, AUDCLNT_STREAMFLAGS_LOOPBACK=0x00020000，缓冲 1 秒
                Native.Check(client.Initialize(0, 0x00020000, 10000000L, 0L, pf, IntPtr.Zero), "初始化回环录音");
                object oc;
                Guid iidCap = Native.IID_IAudioCaptureClient;
                Native.Check(client.GetService(ref iidCap, out oc), "取得录音接口");
                cap = (IAudioCaptureClient)oc;
                blockSize = Math.Max(rate / 10, 256);
                blk = new float[blockSize + 8192];
                rs = new Resampler(rate, OutRate);
                Native.Check(client.Start(), "开始录音");
                running = true;
            }
            catch (Exception ex)
            {
                Error = ex.Message;
                State = 3;
                opened.Set();
                Cleanup(client, cap, pf, dev, en, false);
                if (Finished != null) Finished(this);
                return;
            }

            sw.Start();
            State = 1;
            opened.Set();
            try { CaptureLoop(cap); }
            catch (Exception ex)
            {
                if (Error == null) Error = ex.Message;
                if (Reason == "") Reason = "error";
            }
            State = 2;
            Cleanup(client, cap, pf, dev, en, running);
            Finish();
        }

        static void Cleanup(IAudioClient client, IAudioCaptureClient cap, IntPtr pf, IMMDevice dev, IMMDeviceEnumerator en, bool running)
        {
            try { if (client != null && running) client.Stop(); } catch { }
            try { if (pf != IntPtr.Zero) Marshal.FreeCoTaskMem(pf); } catch { }
            try { if (cap != null) Marshal.ReleaseComObject(cap); } catch { }
            try { if (client != null) Marshal.ReleaseComObject(client); } catch { }
            try { if (dev != null) Marshal.ReleaseComObject(dev); } catch { }
            try { if (en != null) Marshal.ReleaseComObject(en); } catch { }
        }

        void CaptureLoop(IAudioCaptureClient cap)
        {
            double maxSeconds = opt.MaxMinutes * 60;
            double lastStopCheck = 0;
            float[] inter = new float[0];
            float[] mono = new float[0];
            while (true)
            {
                // ---- 1. 取走所有已到的包 ----
                int pkt;
                int hr = cap.GetNextPacketSize(out pkt);
                while (hr >= 0 && pkt > 0)
                {
                    IntPtr data; int frames, flags; long dpos, qpc;
                    hr = cap.GetBuffer(out data, out frames, out flags, out dpos, out qpc);
                    if (hr < 0 || frames <= 0) break;
                    if (mono.Length < frames) mono = new float[frames + 1024];
                    int cnt = frames * channels;
                    if ((flags & 2) != 0)                 // AUDCLNT_BUFFERFLAGS_SILENT：驱动说这是静音
                    {
                        Array.Clear(mono, 0, frames);
                    }
                    else
                    {
                        if (inter.Length < cnt) inter = new float[cnt + 4096];
                        if (isFloat && bits == 32)
                        {
                            Marshal.Copy(data, inter, 0, cnt);
                        }
                        else if (bits == 16)
                        {
                            short[] t = new short[cnt]; Marshal.Copy(data, t, 0, cnt);
                            for (int i = 0; i < cnt; i++) inter[i] = t[i] / 32768f;
                        }
                        else if (bits == 32)
                        {
                            int[] t = new int[cnt]; Marshal.Copy(data, t, 0, cnt);
                            for (int i = 0; i < cnt; i++) inter[i] = t[i] / 2147483648f;
                        }
                        else   // 24 位
                        {
                            byte[] t = new byte[cnt * 3]; Marshal.Copy(data, t, 0, cnt * 3);
                            for (int i = 0; i < cnt; i++)
                            {
                                int v = (t[3 * i] << 8) | (t[3 * i + 1] << 16) | (t[3 * i + 2] << 24);
                                inter[i] = v / 2147483648f;
                            }
                        }
                        float inv = 1f / channels;
                        for (int i = 0; i < frames; i++)
                        {
                            float s = 0;
                            int b = i * channels;
                            for (int c = 0; c < channels; c++) s += inter[b + c];
                            mono[i] = s * inv;
                        }
                    }
                    cap.ReleaseBuffer(frames);

                    float pk = 0;
                    for (int i = 0; i < frames; i++) { float a = Math.Abs(mono[i]); if (a > pk) pk = a; }
                    lock (lv) { if (pk > levelPeak) levelPeak = pk; }
                    if (opt.Probe) { double db = pk > 1e-6 ? 20 * Math.Log10(pk) : -120; if (db > ProbePeakDb) ProbePeakDb = db; }

                    OnPacket(mono, frames);
                    hr = cap.GetNextPacketSize(out pkt);
                }
                if (hr < 0)
                {
                    Error = "录音中断：" + Native.Explain(hr);
                    Reason = "device_lost";
                    return;
                }

                // ---- 2. 停止条件 ----
                double now = sw.Elapsed.TotalSeconds;
                if (stopReason != null) { Reason = stopReason; return; }
                if (opt.Probe) { if (now >= 1.5) { Reason = "probe"; return; } }
                else if (now - lastStopCheck >= 0.25)
                {
                    lastStopCheck = now;
                    try
                    {
                        if (File.Exists(opt.StopFile))
                        {
                            try { File.Delete(opt.StopFile); } catch { }
                            Reason = "stop_file";
                            return;
                        }
                    }
                    catch { }
                }
                if (!started && now >= opt.WaitSeconds) { Reason = "wait_timeout"; return; }
                if (started)
                {
                    if (Armed && now - TLastSound >= opt.SilenceSeconds) { Reason = "silence"; return; }
                    if (now - tFirst >= maxSeconds) { Reason = "max"; return; }
                }
                Thread.Sleep(10);
            }
        }

        // 一个包到了。回环有个特点：系统完全无声时驱动可能整段不送数据，这里按真实时钟把空档补成静音，保证间隔和实际一致
        void OnPacket(float[] x, int n)
        {
            double wallFrames = sw.Elapsed.TotalSeconds * rate;
            if (!haveBase) { baseOffset = wallFrames - n; haveBase = true; }
            else
            {
                double lag = wallFrames - srcTotal - n - baseOffset;
                if (lag < 0) baseOffset += lag;
                else if (lag > 0.3 * rate)
                {
                    long fill = (long)lag;
                    float[] z = new float[4096];
                    long left = fill;
                    while (left > 0)
                    {
                        int c = (int)Math.Min(left, z.Length);
                        Feed(z, c);
                        left -= c;
                    }
                    srcTotal += fill;
                }
            }
            Feed(x, n);
            srcTotal += n;
        }

        void Feed(float[] x, int n)
        {
            int off = 0;
            while (off < n)
            {
                int take = Math.Min(n - off, blockSize - blkN);
                Array.Copy(x, off, blk, blkN, take);
                blkN += take;
                off += take;
                if (blkN >= blockSize)
                {
                    ProcessBlock(blk, blockSize);
                    blkN = 0;
                }
            }
        }

        void ProcessBlock(float[] b, int n)
        {
            double ss = 0;
            for (int i = 0; i < n; i++) ss += (double)b[i] * b[i];
            double rms = Math.Sqrt(ss / n);
            double db = rms > 1e-6 ? 20 * Math.Log10(rms) : -120;
            bool loud = db > opt.ThresholdDb;
            float[] y = rs.Process(b, n);
            double now = sw.Elapsed.TotalSeconds;
            if (opt.Probe) return;

            if (!started)
            {
                if (loud)
                {
                    wav = new WavWriter(outPath, OutRate);
                    foreach (float[] old in preroll) wav.Write(old, old.Length);   // 出声前约 0.4 秒，免得吞掉第一个字
                    preroll.Clear();
                    wav.Write(y, y.Length);
                    started = true;
                    tFirst = now;
                    TLastSound = now;
                    loudSeconds = 0.1;
                    lastLoudEnd = wav.Samples;
                    Heard = true;
                }
                else
                {
                    preroll.Enqueue(y);
                    while (preroll.Count > 4) preroll.Dequeue();
                }
            }
            else
            {
                wav.Write(y, y.Length);
                if (loud)
                {
                    TLastSound = now;
                    loudSeconds += 0.1;
                    lastLoudEnd = wav.Samples;
                    if (loudSeconds >= 3.0) Armed = true;   // 累计有声满 3 秒，才启用静音自动停（防止只有一声提示音就提前结束）
                }
            }
        }

        public string OutPath { get { return outPath; } set { outPath = value; } }

        void Finish()
        {
            try
            {
                FinalElapsed = sw.Elapsed.TotalSeconds;
                if (started && wav != null)
                {
                    // 结尾只留 0.5 秒静音，其余静音丢掉
                    long keep = Math.Min(wav.Samples, lastLoudEnd + OutRate / 2);
                    wav.Close(keep);
                    SavedPath = outPath;
                    SavedSeconds = keep / (double)OutRate;
                }
            }
            catch (Exception ex)
            {
                if (Error == null) Error = "保存文件时出错：" + ex.Message;
            }
            State = 3;
            if (Finished != null)
            {
                try { Finished(this); } catch { }
            }
        }
    }

    // ======================================================================
    //  音量条
    // ======================================================================
    class LevelBar : Control
    {
        public float Value;
        public LevelBar()
        {
            SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.UserPaint, true);
        }
        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.Clear(Color.FromArgb(243, 244, 246));
            int n = 32;
            float gap = 2f;
            float w = (Width - (n + 1) * gap) / n;
            int lit = (int)Math.Round(Math.Max(0f, Math.Min(1f, Value)) * n);
            for (int i = 0; i < n; i++)
            {
                Color c;
                if (i >= lit) c = Color.FromArgb(214, 217, 222);
                else if (i < n * 0.65) c = Color.FromArgb(34, 197, 94);
                else if (i < n * 0.88) c = Color.FromArgb(245, 158, 11);
                else c = Color.FromArgb(220, 38, 38);
                using (SolidBrush br = new SolidBrush(c))
                    g.FillRectangle(br, gap + i * (w + gap), gap, w, Height - 2 * gap);
            }
        }
    }

    // ======================================================================
    //  小窗口
    // ======================================================================
    class MainForm : Form
    {
        readonly Recorder rec;
        readonly Options opt;
        Label lblDot, lblTitle, lblTime, lblCap, lblStatus, lblHint, lblDev;
        LevelBar bar;
        Button btnStop, btnOpen, btnClose;
        System.Windows.Forms.Timer tm;
        float shown;
        bool finished;
        int finishedTick;

        static string Fmt(double s)
        {
            int t = (int)s;
            return (t / 60).ToString("00") + ":" + (t % 60).ToString("00");
        }

        public MainForm(Recorder r, Options o)
        {
            rec = r; opt = o;
            SuspendLayout();
            AutoScaleDimensions = new SizeF(96F, 96F);
            AutoScaleMode = AutoScaleMode.Dpi;
            Font = new Font("Microsoft YaHei UI", 9F);
            Text = "录音小窗";
            try   // 标题栏/任务栏的小图标：一个红点（运行时画的，不带任何图标文件）
            {
                using (Bitmap bm = new Bitmap(32, 32))
                using (Graphics ig = Graphics.FromImage(bm))
                {
                    ig.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
                    ig.Clear(Color.Transparent);
                    using (SolidBrush ib = new SolidBrush(Color.FromArgb(220, 38, 38))) ig.FillEllipse(ib, 3, 3, 26, 26);
                    Icon = Icon.FromHandle(bm.GetHicon());
                }
            }
            catch { }
            FormBorderStyle = FormBorderStyle.FixedSingle;
            MaximizeBox = false;
            TopMost = true;
            BackColor = Color.White;
            StartPosition = FormStartPosition.Manual;
            ClientSize = new Size(380, 300);

            lblDot = new Label(); lblDot.Text = "●"; lblDot.Font = new Font("Microsoft YaHei UI", 20F);
            lblDot.ForeColor = Color.FromArgb(220, 38, 38); lblDot.SetBounds(14, 8, 34, 42);
            lblTitle = new Label(); lblTitle.Text = "正在录音"; lblTitle.Font = new Font("Microsoft YaHei UI", 16F, FontStyle.Bold);
            lblTitle.SetBounds(48, 14, 170, 34);
            lblTime = new Label(); lblTime.Text = "00:00"; lblTime.Font = new Font("Consolas", 22F, FontStyle.Bold);
            lblTime.TextAlign = ContentAlignment.MiddleRight; lblTime.SetBounds(220, 10, 148, 40);
            bar = new LevelBar(); bar.SetBounds(18, 60, 344, 22);
            lblCap = new Label(); lblCap.Text = "声音电平：条在跳 = 录到声音了；一直不动 = 没录到";
            lblCap.Font = new Font("Microsoft YaHei UI", 8.5F); lblCap.ForeColor = Color.FromArgb(107, 114, 128); lblCap.SetBounds(18, 85, 344, 18);
            lblStatus = new Label(); lblStatus.Font = new Font("Microsoft YaHei UI", 10.5F);
            lblStatus.ForeColor = Color.FromArgb(31, 41, 55); lblStatus.SetBounds(18, 110, 344, 48);
            lblStatus.Text = "还没听到声音。现在去电脑微信点第一条语音，让它自动连播。";

            btnStop = new Button(); btnStop.Text = "停止并保存"; btnStop.Font = new Font("Microsoft YaHei UI", 14F, FontStyle.Bold);
            btnStop.FlatStyle = FlatStyle.Flat; btnStop.FlatAppearance.BorderSize = 0;
            btnStop.BackColor = Color.FromArgb(220, 38, 38); btnStop.ForeColor = Color.White; btnStop.SetBounds(18, 162, 344, 58);
            btnStop.Cursor = Cursors.Hand; btnStop.Click += OnStopClick;
            btnOpen = new Button(); btnOpen.Text = "打开文件夹"; btnOpen.Font = new Font("Microsoft YaHei UI", 13F, FontStyle.Bold);
            btnOpen.FlatStyle = FlatStyle.Flat; btnOpen.FlatAppearance.BorderSize = 0;
            btnOpen.BackColor = Color.FromArgb(220, 38, 38); btnOpen.ForeColor = Color.White; btnOpen.SetBounds(18, 162, 168, 58);
            btnOpen.Cursor = Cursors.Hand; btnOpen.Click += OnOpenClick; btnOpen.Visible = false;
            btnClose = new Button(); btnClose.Text = "关闭"; btnClose.Font = new Font("Microsoft YaHei UI", 13F, FontStyle.Bold);
            btnClose.FlatStyle = FlatStyle.Flat; btnClose.FlatAppearance.BorderSize = 0;
            btnClose.BackColor = Color.FromArgb(229, 231, 235); btnClose.ForeColor = Color.FromArgb(31, 41, 55); btnClose.SetBounds(194, 162, 168, 58);
            btnClose.Cursor = Cursors.Hand; btnClose.Click += delegate { Close(); }; btnClose.Visible = false;

            lblHint = new Label(); lblHint.Text = "录之前先关掉音乐和视频";
            lblHint.Font = new Font("Microsoft YaHei UI", 10.5F, FontStyle.Bold); lblHint.ForeColor = Color.FromArgb(217, 119, 6);
            lblHint.SetBounds(18, 232, 344, 24);
            lblDev = new Label(); lblDev.Font = new Font("Microsoft YaHei UI", 8.5F); lblDev.ForeColor = Color.FromArgb(107, 114, 128);
            lblDev.Text = "只录电脑播放的声音，不录麦克风" + (rec.DeviceName.Length > 0 ? "\r\n当前录的设备：" + rec.DeviceName : "");
            lblDev.SetBounds(18, 258, 344, 36);

            Controls.AddRange(new Control[] { lblDot, lblTitle, lblTime, bar, lblCap, lblStatus, btnStop, btnOpen, btnClose, lblHint, lblDev });
            ResumeLayout(false);

            Rectangle wa = Screen.PrimaryScreen.WorkingArea;
            Location = new Point(Math.Max(wa.Left, wa.Right - Width - 24), wa.Top + 24);

            tm = new System.Windows.Forms.Timer();
            tm.Interval = 50;
            tm.Tick += OnTick;
            tm.Start();
        }

        void OnStopClick(object s, EventArgs e)
        {
            btnStop.Enabled = false;
            btnStop.Text = "正在保存…";
            rec.RequestStop("user");
        }

        void OnOpenClick(object s, EventArgs e)
        {
            try
            {
                if (rec.SavedPath != null) Process.Start("explorer.exe", "/select,\"" + rec.SavedPath + "\"");
                else Process.Start("explorer.exe", "\"" + opt.OutDir + "\"");
            }
            catch { }
        }

        void OnTick(object s, EventArgs e)
        {
            if (rec.State < 3)
            {
                double el = rec.Elapsed;
                lblTime.Text = Fmt(el);
                lblDot.ForeColor = (((int)(el * 2)) % 2 == 0) ? Color.FromArgb(220, 38, 38) : Color.FromArgb(252, 165, 165);

                float lv = rec.ReadLevel();
                float v = 0;
                if (lv > 1e-5f) v = (float)((20 * Math.Log10(lv) + 60) / 60.0);
                v = Math.Max(0f, Math.Min(1f, v));
                shown = (v > shown) ? v : shown * 0.82f;
                bar.Value = shown;
                bar.Invalidate();

                if (!rec.Heard)
                    lblStatus.Text = "还没听到声音。现在去电脑微信点第一条语音，让它自动连播。";
                else if (!rec.Armed)
                    lblStatus.Text = "听到声音了，继续录…";
                else
                {
                    double quiet = el - rec.TLastSound;
                    if (quiet < 1.0)
                        lblStatus.Text = "录到声音了。全部播完后，安静 " + opt.SilenceSeconds.ToString("0.##", CultureInfo.InvariantCulture) + " 秒会自动停止并保存；想马上结束就点下面的大按钮。";
                    else
                        lblStatus.Text = "安静了 " + ((int)quiet) + " 秒，再安静 " + Math.Max(0, (int)Math.Ceiling(opt.SilenceSeconds - quiet)) + " 秒就自动停止并保存。";
                }
            }
            else if (!finished)
            {
                EnterFinished();
            }
            else
            {
                // 已保存：按 AutoCloseSeconds 自动关；没录到/出错：停留一会儿让人看清再自动关（免得残留的窗口挡住下一次启动）
                int limit = (rec.SavedPath != null) ? opt.AutoCloseSeconds : (rec.Error != null ? 60 : 15);
                if (opt.AutoCloseSeconds <= 0) limit = 0;
                if (limit > 0)
                {
                    int left = limit - (Environment.TickCount - finishedTick) / 1000;
                    if (left <= 0) { Close(); return; }
                    if (rec.SavedPath != null)
                        lblStatus.Text = "已保存：" + Path.GetFileName(rec.SavedPath) + "\r\n时长 " + Fmt(rec.SavedSeconds) + "；" + left + " 秒后自动关闭";
                    else
                        lblHint.Text = left + " 秒后自动关闭";
                }
            }
        }

        void EnterFinished()
        {
            finished = true;
            finishedTick = Environment.TickCount;
            tm.Interval = 250;
            lblTime.Text = Fmt(rec.FinalElapsed);
            bar.Value = 0; bar.Invalidate();
            btnStop.Visible = false;
            btnClose.Visible = true;
            btnOpen.Visible = true;
            lblCap.Text = "";
            if (rec.SavedPath != null)
            {
                lblDot.ForeColor = Color.FromArgb(22, 163, 74);
                lblTitle.Text = "已保存";
                lblStatus.Text = "已保存：" + Path.GetFileName(rec.SavedPath) + "\r\n时长 " + Fmt(rec.SavedSeconds);
                lblHint.Text = "可以回到 WorkBuddy 继续了";
                lblHint.ForeColor = Color.FromArgb(22, 163, 74);
            }
            else if (rec.Error != null)
            {
                lblDot.ForeColor = Color.FromArgb(107, 114, 128);
                lblTitle.Text = "出错了";
                lblStatus.Text = rec.Error;
                lblHint.Text = "";
                btnOpen.Visible = false; btnClose.SetBounds(18, 162, 344, 58);
            }
            else
            {
                lblDot.ForeColor = Color.FromArgb(107, 114, 128);
                lblTitle.Text = "没有录到声音";
                lblStatus.Text = (rec.Reason == "wait_timeout")
                    ? "等了很久也没听到声音，所以没有生成文件。请确认微信语音真的在播放，再重新开始。"
                    : "还没录到任何声音，所以没有生成文件。";
                lblHint.Text = "";
                btnOpen.Visible = false; btnClose.SetBounds(18, 162, 344, 58);
            }
        }

        protected override void OnFormClosing(FormClosingEventArgs e)
        {
            if (rec.State < 3)
            {
                rec.RequestStop("window_closed");
                rec.WaitDone(8000);
            }
            base.OnFormClosing(e);
        }
    }

    // ======================================================================
    //  入口
    // ======================================================================
    public static class App
    {
        // 标准输出被重定向（给程序/AI 读）时按 UTF-8 写，避免中文设备名乱码；直接在控制台里看就走普通输出
        static void Out(string s)
        {
            try
            {
                if (Console.IsOutputRedirected)
                {
                    byte[] b = new UTF8Encoding(false).GetBytes(s + "\r\n");
                    Stream so = Console.OpenStandardOutput();
                    so.Write(b, 0, b.Length);
                    so.Flush();
                }
                else Console.WriteLine(s);
            }
            catch { }
        }

        static void WriteResult(Options o, string text)
        {
            try
            {
                Directory.CreateDirectory(Path.GetDirectoryName(o.ResultFile));
                string tmp = o.ResultFile + ".tmp";
                File.WriteAllText(tmp, text, new UTF8Encoding(false));
                if (File.Exists(o.ResultFile)) File.Delete(o.ResultFile);
                File.Move(tmp, o.ResultFile);
            }
            catch { }
        }

        static string Inv(double d) { return d.ToString("0.0", CultureInfo.InvariantCulture); }

        // 提示框：挂在一个置顶的看不见的小窗口下面，保证弹出来时一定在最前面（后台启动时不会被别的窗口盖住）
        static bool noDialog;
        static void Box(string text, MessageBoxIcon icon)
        {
            if (noDialog) return;
            try
            {
                using (Form owner = new Form())
                {
                    owner.TopMost = true;
                    owner.ShowInTaskbar = false;
                    owner.StartPosition = FormStartPosition.CenterScreen;
                    owner.Size = new Size(1, 1);
                    owner.Show();
                    MessageBox.Show(owner, text, "录音小窗", MessageBoxButtons.OK, icon);
                }
            }
            catch { }
        }

        // 技术细节只写日志文件；给人看的提示一律大白话
        static void LogError(Options o, string what, string detail)
        {
            try
            {
                if (string.IsNullOrEmpty(o.ErrorLog)) return;
                Directory.CreateDirectory(Path.GetDirectoryName(o.ErrorLog));
                File.AppendAllText(o.ErrorLog,
                    DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture) + " [" + what + "]\r\n" + detail + "\r\n----\r\n",
                    new UTF8Encoding(false));
            }
            catch { }
        }

        static void Fail(Options o, string what, Exception ex)
        {
            LogError(o, what, ex.ToString());
            string plain = "录音小窗没能正常运行（" + what + "）。请把这个提示截图发给我们，我们来处理。";
            WriteResult(o, "STATE=DONE\r\nRESULT=ERROR\r\nMESSAGE=" + plain + "\r\nDETAIL_FILE=" + o.ErrorLog + "\r\nPID=" + Process.GetCurrentProcess().Id + "\r\n");
            try
            {
                Box(plain + "\r\n\r\n（技术信息已保存在：" + o.ErrorLog + "）", MessageBoxIcon.Warning);
            }
            catch { }
        }

        static void OnFinished(Options o, Recorder r)
        {
            StringBuilder sb = new StringBuilder();
            sb.AppendLine("STATE=DONE");
            if (r.SavedPath != null)
            {
                sb.AppendLine("RESULT=OK");
                sb.AppendLine("PATH=" + r.SavedPath);
                sb.AppendLine("SECONDS=" + Inv(r.SavedSeconds));
                sb.AppendLine("REASON=" + r.Reason);
                Out("RESULT: OK seconds=" + Inv(r.SavedSeconds) + " path=" + r.SavedPath);
            }
            else if (r.Error != null)
            {
                sb.AppendLine("RESULT=ERROR");
                sb.AppendLine("MESSAGE=" + r.Error.Replace("\r", " ").Replace("\n", " "));
                Out("RESULT: ERROR " + r.Error);
            }
            else
            {
                sb.AppendLine("RESULT=NO_SOUND");
                sb.AppendLine("REASON=" + r.Reason);
                Out("RESULT: NO_SOUND");
            }
            sb.AppendLine("PID=" + Process.GetCurrentProcess().Id);
            WriteResult(o, sb.ToString());
        }

        public static int Run(Options o)
        {
            noDialog = o.NoDialog;
            if (o.ListDevices) return DoList();
            if (o.Probe) return DoProbe(o);
            int code = 0;
            Thread t = new Thread(delegate()
            {
                try { code = RunUi(o); }
                catch (Exception ex) { code = 3; Fail(o, "运行中出错", ex); }
            });
            t.SetApartmentState(ApartmentState.STA);
            t.Start();
            t.Join();
            return code;
        }

        static int DoList()
        {
            try
            {
                foreach (string[] d in Recorder.ListRenderDevices())
                    Out("DEVICE: " + d[0] + (d[1] == "default" ? "   <- 当前默认" : ""));
                return 0;
            }
            catch (Exception ex) { Out("ERROR: " + ex.Message); return 3; }
        }

        static int DoProbe(Options o)
        {
            Recorder r = new Recorder(o);
            r.Start();
            r.WaitDone(6000);
            if (r.Error != null) { Out("PROBE: ERROR " + r.Error); return 3; }
            Out("DEVICE: " + r.DeviceName);
            Out("FORMAT: " + r.FormatText);
            Out("PEAK_DB: " + r.ProbePeakDb.ToString("0.0", CultureInfo.InvariantCulture));
            Out("PROBE: OK");
            return 0;
        }

        static int RunUi(Options o)
        {
            bool created;
            Mutex mutex = new Mutex(true, "Local\\RecWin_SingleInstance_v1", out created);
            if (!created)
            {
                Box("录音小窗已经开着了。\r\n请先在那个窗口里点「停止并保存」，再重新开始。", MessageBoxIcon.Information);
                return 4;
            }
            try
            {
                try { Native.SetProcessDPIAware(); } catch { }
                Application.EnableVisualStyles();
                try { Application.SetCompatibleTextRenderingDefault(false); } catch { }
                Application.SetUnhandledExceptionMode(UnhandledExceptionMode.CatchException);
                Application.ThreadException += delegate(object sender, ThreadExceptionEventArgs te)
                {
                    LogError(o, "界面出现小故障（已忽略，录音不受影响）", te.Exception.ToString());
                };

                Directory.CreateDirectory(o.OutDir);
                try { if (File.Exists(o.StopFile)) File.Delete(o.StopFile); } catch { }   // 清掉上次遗留的停止信号
                string stamp = DateTime.Now.ToString("yyyyMMdd_HHmmss", CultureInfo.InvariantCulture);

                Recorder r = new Recorder(o);
                r.OutPath = Path.Combine(o.OutDir, o.Name + "_" + stamp + ".wav");
                r.Finished = delegate(Recorder rr) { OnFinished(o, rr); };
                int pid = Process.GetCurrentProcess().Id;
                WriteResult(o, "STATE=STARTING\r\nPID=" + pid + "\r\n");
                r.Start();
                if (r.Error != null || r.State == 0)
                {
                    string msg = r.Error ?? "录音设备没有及时响应";
                    if (r.Error == null) OnFinished(o, r);
                    LogError(o, "录音设备打不开", msg);
                    Box("录音没能启动：\r\n" + msg + "\r\n\r\n请把这个提示截图发给我们，我们来处理。", MessageBoxIcon.Warning);
                    return 3;
                }
                WriteResult(o, "STATE=RECORDING\r\nPID=" + pid + "\r\nDEVICE=" + r.DeviceName + "\r\nFORMAT=" + r.FormatText +
                    "\r\nOUTDIR=" + o.OutDir + "\r\nSTARTED=" + DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss", CultureInfo.InvariantCulture) + "\r\n");
                Out("STATUS: STARTED device=" + r.DeviceName);

                MainForm f = new MainForm(r, o);
                Application.Run(f);
                r.WaitDone(8000);
                if (r.SavedPath != null) return 0;
                if (r.Error != null) return 3;
                return 2;
            }
            finally
            {
                try { mutex.ReleaseMutex(); } catch { }
            }
        }
    }
}
'@

try {
    # -IgnoreWarnings：编译器的「警告」不能当成错误（有些机器上 $ErrorActionPreference='Stop' 会把警告升级成报错）
    Add-Type -TypeDefinition $source -Language CSharp -IgnoreWarnings -ReferencedAssemblies System.Windows.Forms, System.Drawing -WarningAction SilentlyContinue
} catch {
    Report-Failure '准备录音组件时出错' ($_ | Out-String)
    exit 3
}

$o = New-Object RecWin.Options
$o.OutDir = $OutDir
$o.Name = $Name
$o.SilenceSeconds = $SilenceSeconds
$o.MaxMinutes = $MaxMinutes
$o.WaitSeconds = $WaitSeconds
$o.ThresholdDb = $ThresholdDb
$o.AutoCloseSeconds = $AutoCloseSeconds
$o.ResultFile = $ResultFile
$o.StopFile = $StopFile
$o.ErrorLog = $ErrorLog
$o.Device = $Device
$o.NoDialog = [bool]$NoDialog
$o.Probe = [bool]$Probe
$o.ListDevices = [bool]$ListDevices
try {
    $code = [RecWin.App]::Run($o)
} catch {
    Report-Failure '运行中出错' ($_ | Out-String)
    exit 3
}
exit $code
