using System;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Threading.Tasks;
using System.Windows.Forms;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Diagnostics;
using Microsoft.Win32;
using System.Runtime.InteropServices;
class Ink:Form {
    internal readonly List<Stroke> strokes=new List<Stroke>();
    internal int colorId,weight=1;
    internal float scale=1;
    internal float WidthOfPen=>new[]{3,5,9}[weight]*scale;
    internal Rectangle area;
    internal volatile bool pen=true;
    bool active,copyPending;
    int errors;
    Surface shield;
    Bar bar;
    readonly Timer clock=new Timer{Interval=500};
    readonly NotifyIcon tray=new NotifyIcon();
    readonly ContextMenuStrip menu=new ContextMenuStrip();
    readonly Keys[] keys={Keys.D,Keys.C,Keys.Z,Keys.X,Keys.S,Keys.M,Keys.W,Keys.Escape};
    readonly object gate=new object();
    string token,flash="";
    DateTime until;
    int epoch,serial,revision;
    Frame live,marked;
    bool exclude=true;
    bool startKey;
    string options=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"InkScreen","pen.txt");
    internal string StatusText=> DateTime.UtcNow<until?flash:Channel.Broken?"仅复制":"共享中";
    void Flash(string msg){flash=msg;until=DateTime.UtcNow.AddSeconds(1.2);bar?.Invalidate();}
    public Ink(){
        ShowInTaskbar=false;FormBorderStyle=FormBorderStyle.None;
        var handle=Handle;
        try{var vals=File.ReadAllBytes(options);if(vals.Length==2&&vals[0]<8&&vals[1]<3){colorId=vals[0];weight=vals[1];}}catch{}
        startKey=Register(0);
        tray.Icon=Icon.ExtractAssociatedIcon(Application.ExecutablePath);
        tray.Text="InkScreen · 屏幕画笔";
        tray.ContextMenuStrip=menu;
        tray.MouseClick+=(s,e)=>{if(e.Button==MouseButtons.Left)Action(0);};
        menu.Opening+=(s,e)=>{menu.Items[0].Text=active?"停止共享   Ctrl+Alt+D":"开始标注   Ctrl+Alt+D";};
        menu.Items.Add("开关画笔",null,(s,e)=>Action(0));
        menu.Items.Add("使用说明",null,(s,e)=>Help());
        menu.Items.Add("连接 Codex",null,(s,e)=>{Stop();Setup.Connect(false);});
        menu.Items.Add("连接其他 Codex 配置目录…",null,(s,e)=>{Stop();Setup.Choose();});
        menu.Items.Add(new ToolStripSeparator());
        menu.Items.Add("退出 InkScreen",null,(s,e)=>Shutdown());
        tray.Visible=true;
        SystemEvents.DisplaySettingsChanged+=DisplayChanged;
        SystemEvents.SessionSwitch+=SessionChanged;
        SystemEvents.PowerModeChanged+=PowerChanged;
        Channel.Serve(Read);
        clock.Tick+=(s,e)=>{Snap(false);bar?.Invalidate();};
        if(!startKey)Notify("Ctrl+Alt+D 已被占用，请单击托盘图标开始标注。");
    }
    void DisplayChanged(object s,EventArgs e){PostStop();}
    void SessionChanged(object s,SessionSwitchEventArgs e){PostStop();}
    void PowerChanged(object s,PowerModeChangedEventArgs e){if(e.Mode==PowerModes.Suspend)PostStop();}
    void PostStop(){if(IsHandleCreated)BeginInvoke((Action)Stop);}
    void Shutdown(){Stop();tray.Visible=false;Application.ExitThread();}
    void Help(){
        MessageBox.Show("把鼠标移到目标屏幕，按 Ctrl + Alt + D，或单击托盘笔尖图标开始。\n画好后在 Codex 里说「看我刚圈的地方」。\n\nCtrl + Alt + C    换颜色       Ctrl + Alt + W    调粗细\nCtrl + Alt + M    切换鼠标    Ctrl + Alt + S    复制图\nCtrl + Alt + Z    撤销          Ctrl + Alt + X    清空\n\n右键撤销，拖动工具栏左侧可移动它。\nEsc 停止并清空。鼠标模式仍在共享屏幕。\n\n首次安装后请完全重启 Codex。共享期间 Codex 按需读取整个显示器的可见画面和笔迹，不录音。","InkScreen  ·  屏幕画笔",MessageBoxButtons.OK,MessageBoxIcon.Information);
    }
    void Notify(string note){tray.ShowBalloonTip(3500,"InkScreen",note,ToolTipIcon.Info);}
    bool Register(int i)=>Win.RegisterHotKey(Handle,601+i,(uint)(0x4000|(i==7?0:3)),(uint)keys[i]);
    protected override void WndProc(ref Message m){
        if(m.Msg==0x0312){Action(m.WParam.ToInt32()-601);return;}
        if(m.Msg==0x0011||m.Msg==0x0016)Stop();
        if(m.Msg==0x007E)PostStop();
        base.WndProc(ref m);
    }
    internal void Action(int k){
        if(k==0){if(active)Stop();else Start();return;}
        if(!active)return;
        switch(k){
            case 1:SelectColor((colorId+1)%8);break;
            case 2:Undo();break;
            case 3:shield.Cancel();strokes.Clear();Edited();break;
            case 4:copyPending=true;Snap(false);break;
            case 5:
                shield.Finish();pen=!pen;
                if(pen){shield.Show();shield.RefreshGlass();bar.BringToFront();}
                else shield.Hide();
                lock(gate){live=null;revision++;}
                Snap(false);bar.Invalidate();break;
            case 6:weight=(weight+1)%3;bar.Invalidate();break;
            case 7:Stop();break;
        }
    }
    internal void SelectColor(int i){colorId=i;bar?.Invalidate();}
    internal void Undo(){
        if(strokes.Count==0)return;
        shield.Cancel();strokes.RemoveAt(strokes.Count-1);Edited();
    }
    void Edited(){
        lock(gate){live=null;marked=null;revision++;}
        shield.RefreshGlass();Snap(false,true);
    }
    void Start(){
        var screen=Screen.FromPoint(Cursor.Position);
        area=screen.Bounds;
        errors=0;until=DateTime.MinValue;
        pen=true;
        try {
            shield=new Surface(this,area);
            var unused=shield.Handle;
            shield.Prepare(area);shield.Show();
            scale=Math.Max(1,Win.GetDpiForWindow(shield.Handle)/96f);
            bar=new Bar(this,screen.WorkingArea);bar.Show();
            exclude=Win.SetWindowDisplayAffinity(shield.Handle,0x11);
            Win.SetWindowDisplayAffinity(bar.Handle,0x11);
            for(int i=1;i<keys.Length;i++)if(!Register(i))Notify(keys[i]+" 快捷键已被占用，可使用工具栏。");
            lock(gate){active=true;epoch++;revision=0;serial=0;token=Guid.NewGuid().ToString("N");}
            tray.Text="InkScreen · 正在共享";
            clock.Start();Snap(false);
        } catch(Exception ex){Stop();Notify("无法开启画笔。"+ex.Message);}
    }
    internal void Stop(){
        lock(gate){active=false;epoch++;live=null;marked=null;token=null;}
        clock.Stop();copyPending=queued=waitingMark=waitingEdit=false;
        for(int i=1;i<keys.Length;i++)Win.UnregisterHotKey(Handle,601+i);
        shield?.Cancel();bar?.Dispose();shield?.Dispose();shield=null;bar=null;strokes.Clear();
        tray.Text="InkScreen · 屏幕画笔";
        try{Directory.CreateDirectory(Path.GetDirectoryName(options));File.WriteAllBytes(options,new byte[]{(byte)colorId,(byte)weight});}catch{}
    }
    Frame Read(int mode){
        lock(gate){
            if(!active)return new Frame(Channel.Offline);
            if(mode==0)return new Frame((pen?"画笔共享":"鼠标共享")+"#"+token+"#"+serial);
            Frame f=mode==2?marked:live;
            if(f==null)return new Frame(mode==2?"还没有落笔快照。":"画面更新中，请稍后重试。");
            int age=(int)(DateTime.UtcNow-f.Time).TotalSeconds;
            if(mode==1&&age>3)return new Frame("画面过期，请重新开启共享。");
            int generation=epoch;
            BeginInvoke((Action)(()=>{if(generation==epoch)Flash("已读取");}));
            return new Frame((mode==2?"落笔快照，":"当前画面，")+age+" 秒前。"+f.Note,f.Data);
        }
    }
    static readonly ImageCodecInfo jpeg=ImageCodecInfo.GetImageEncoders().First(e=>e.MimeType=="image/jpeg");
    static byte[] Compress(Bitmap raw){
        float ratio=Math.Min(1,2048f/Math.Max(raw.Width,raw.Height));
        using(var scaled=new Bitmap(Math.Max(1,(int)(ratio*raw.Width)),Math.Max(1,(int)(ratio*raw.Height)),PixelFormat.Format24bppRgb))
        using(var ms=new MemoryStream())
        using(var ep=new EncoderParameters(1)){
            using(var g=Graphics.FromImage(scaled)){
                g.InterpolationMode=InterpolationMode.HighQualityBilinear;g.DrawImage(raw,0,0,scaled.Width,scaled.Height);
            }
            ep.Param[0]=new EncoderParameter(System.Drawing.Imaging.Encoder.Quality,86L);
            scaled.Save(ms,jpeg,ep);
            return ms.ToArray();
        }
    }
    bool running,queued,waitingMark,waitingEdit;
    int seq,lastPublished;
    internal async void Snap(bool mark,bool edit=false){
        if(!active)return;
        if(mark){lock(gate){live=null;revision++;}waitingMark=true;}
        if(edit){waitingMark=false;waitingEdit=true;}
        if(running){queued=true;return;}
        int gen=epoch,rev=revision,number=++seq;
        bool keep=(waitingMark||waitingEdit)&&pen&&strokes.Count>0;
        bool advance=waitingMark;
        waitingMark=waitingEdit=false;
        running=true;
        try{
            var now=DateTime.UtcNow;
            using(var image=new Bitmap(area.Width,area.Height,PixelFormat.Format32bppRgb)){
                using(var g=Graphics.FromImage(image)){
                    IntPtr src=Win.GetDC(IntPtr.Zero),dst=g.GetHdc();
                    try{
                        if(!Win.BitBlt(dst,0,0,area.Width,area.Height,src,area.X,area.Y,0x40CC0020))throw new InvalidOperationException("无法读取屏幕");
                    }finally{g.ReleaseHdc(dst);Win.ReleaseDC(IntPtr.Zero,src);}
                    if(pen&&exclude)foreach(var s in strokes)s.Paint(g);
                }
                if(copyPending){
                    copyPending=false;
                    try{Clipboard.SetImage(image);Flash("已复制");}catch{Flash("请重试");}
                }
                var info=$"{area.Width}×{area.Height} 像素，{(pen?strokes.Count:0)} 笔。"+(pen?"最近笔迹边界（左上原点，左上右下）"+string.Join(" ",strokes.Skip(Math.Max(0,strokes.Count-6)).Select(x=>x.Description())):"鼠标模式，最近标注可用 marked 读取。");
                byte[] data=await Task.Run(()=>Compress(image));
                lock(gate){
                    if(!active||epoch!=gen||number<=lastPublished)return;
                    if(rev!=revision){
                        if(keep&&!pen&&!waitingEdit&&strokes.Count>0){marked=new Frame(info,data){Time=now};if(advance)serial++;}
                        return;
                    }
                    errors=0;lastPublished=number;
                    live=new Frame(info,data){Time=now};
                    if(keep){marked=live;if(advance)serial++;}
                }
            }
        }catch(Exception){
            if(gen==epoch&&active){
                lock(gate){live=null;}
                Flash("重试中");
                if(++errors>=4){Stop();Notify("屏幕暂时无法读取，已停止共享。");}
            }
        }finally{
            running=false;
            if(queued){queued=false;if(active)BeginInvoke((Action)(()=>Snap(false)));}
        }
    }
    protected override void Dispose(bool disposing){
        if(disposing){
            SystemEvents.DisplaySettingsChanged-=DisplayChanged;SystemEvents.SessionSwitch-=SessionChanged;SystemEvents.PowerModeChanged-=PowerChanged;
            if(IsHandleCreated){Stop();Win.UnregisterHotKey(Handle,601);}
            clock.Dispose();tray.Dispose();menu.Dispose();
        }
        base.Dispose(disposing);
    }
    [STAThread] public static int Main(string[] args){
        try{Win.SetProcessDpiAwarenessContext((IntPtr)(-4));}catch{}
        Application.EnableVisualStyles();Application.SetCompatibleTextRenderingDefault(false);
        if(args.Contains("--remove")){Setup.Remove();return 0;}
        if(args.Contains("--install")){Setup.Connect(true);return 0;}
        bool primary;
        using(var single=new System.Threading.Mutex(true,@"Local\"+Channel.PipeName,out primary)){
            if(!primary){MessageBox.Show("InkScreen 已运行，请单击系统托盘笔尖图标。","InkScreen");return 0;}
            using(var ink=new Ink()){
                Application.ThreadException+=(s,e)=>{ink.Stop();ink.Notify("画笔已安全退出共享。"+e.Exception.Message);};
                if(args.Contains("--welcome"))ink.Help();
                Application.Run();
            }
        }
        return 0;
    }
}
