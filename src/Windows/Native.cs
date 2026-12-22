using System;
using System.Windows.Forms;
using System.Drawing;
using System.Drawing.Imaging;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.ComponentModel;
using System.Collections.Generic;
using System.Linq;
static class Win {
    [DllImport("user32.dll")]internal static extern bool SetProcessDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")]internal static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("user32.dll")]internal static extern bool RegisterHotKey(IntPtr hwnd,int id,uint modifiers,uint key);
    [DllImport("user32.dll")]internal static extern bool UnregisterHotKey(IntPtr hwnd,int id);
    [DllImport("user32.dll")]internal static extern bool SetWindowDisplayAffinity(IntPtr hwnd,uint affinity);
    [DllImport("user32.dll")]internal static extern IntPtr GetDC(IntPtr hwnd);
    [DllImport("user32.dll")]internal static extern int ReleaseDC(IntPtr hwnd,IntPtr dc);
    [DllImport("gdi32.dll")]internal static extern IntPtr CreateCompatibleDC(IntPtr dc);
    [DllImport("gdi32.dll")]internal static extern IntPtr SelectObject(IntPtr dc,IntPtr bmp);
    [DllImport("gdi32.dll")]internal static extern bool DeleteObject(IntPtr obj);
    [DllImport("gdi32.dll")]internal static extern bool DeleteDC(IntPtr dc);
    [DllImport("gdi32.dll")]internal static extern bool BitBlt(IntPtr dst,int x,int y,int width,int height,IntPtr src,int sx,int sy,uint op);
    [DllImport("gdi32.dll")]internal static extern IntPtr CreateDIBSection(IntPtr dc,ref Info header,uint usage,out IntPtr bits,IntPtr section,uint offset);
    [StructLayout(LayoutKind.Sequential)] internal struct Info {
        public uint size;public int w,h;public ushort planes,bpp;public uint compression,imageSize;public int dx,dy;public uint colors,important;
    }
    [DllImport("user32.dll",SetLastError=true)]internal static extern bool UpdateLayeredWindow(IntPtr hwnd,IntPtr dc,ref Point pos,ref Size size,IntPtr src,ref Point origin,uint color,ref uint blend,uint flags);
}
class Stroke {
    internal static Color[] Palette={Color.FromArgb(255,70,77),Color.FromArgb(255,148,47),Color.FromArgb(255,224,67),Color.FromArgb(41,228,150),Color.FromArgb(49,203,255),Color.FromArgb(101,116,255),Color.FromArgb(195,121,255),Color.White};
    internal static string[] Names={"红","橙","黄","绿","青","蓝","紫","白"};
    public int ColorId;
    public float Width;
    public List<Point> Points=new List<Point>();
    public string Description(){
        return Names[ColorId]+"色["+Points.Min(p=>p.X)+","+Points.Min(p=>p.Y)+","+Points.Max(p=>p.X)+","+Points.Max(p=>p.Y)+"]";
    }
    public void Paint(Graphics g){
        if(Points.Count==0)return;
        g.SmoothingMode=SmoothingMode.AntiAlias;
        var pts=Points.ToArray();
        foreach(bool outline in new[]{true,false}){
            float w=Width+(outline?1.8f:0);
            var c=outline?Color.FromArgb(100,0,0,0):Palette[ColorId];
            using(var p=new Pen(c,w){StartCap=LineCap.Round,EndCap=LineCap.Round,LineJoin=LineJoin.Round}){
                if(pts.Length==1) {using(var brush=new SolidBrush(c))g.FillEllipse(brush,pts[0].X-w/2,pts[0].Y-w/2,w,w);}
                else g.DrawLines(p,pts);
            }
        }
    }
}
class Floating:Form {
    protected override bool ShowWithoutActivation => true;
    protected override CreateParams CreateParams {get{var cp=base.CreateParams;cp.ExStyle|=0x08000080;return cp;}}
    public Floating(){
        StartPosition=FormStartPosition.Manual;AutoScaleMode=AutoScaleMode.None;
        FormBorderStyle=FormBorderStyle.None;ShowInTaskbar=false;TopMost=true;
    }
    protected override void WndProc(ref Message m) {
        if(m.Msg==0x21){m.Result=(IntPtr)3;return;}
        base.WndProc(ref m);
    }
}
sealed class Surface:Floating {
    readonly Ink a;
    IntPtr dc,bmp,old;
    Bitmap bitmap;
    bool dragging,dirty;
    readonly Timer ticks=new Timer(){Interval=16};
    protected override CreateParams CreateParams {get{var cp=base.CreateParams;cp.ExStyle|=0x80000;return cp;}}
    public Surface(Ink host,Rectangle screen){
        a=host; Bounds=screen; Cursor=Cursors.Cross;
        ticks.Tick+=(s,e)=>{if(dirty) RefreshGlass();};
    }
    public void Prepare(Rectangle screen){
        Bounds=screen;
        dc=Win.CreateCompatibleDC(IntPtr.Zero);
        var info=new Win.Info{size=40,w=screen.Width,h=-screen.Height,planes=1,bpp=32};
        IntPtr ptr;
        bmp=Win.CreateDIBSection(dc,ref info,0,out ptr,IntPtr.Zero,0);
        if(bmp==IntPtr.Zero||ptr==IntPtr.Zero) throw new Win32Exception();
        old=Win.SelectObject(dc,bmp);
        bitmap=new Bitmap(info.w,-info.h,info.w*4,PixelFormat.Format32bppPArgb,ptr);
        RefreshGlass();
        ticks.Start();
    }
    public void RefreshGlass(){
        if(bitmap==null)return;
        dirty=false;
        using(var g=Graphics.FromImage(bitmap)){
            g.Clear(Color.FromArgb(2,0,0,0));
            foreach(var stroke in a.strokes)stroke.Paint(g);
        }
        var area=a.area;var pos=area.Location;var sz=area.Size;var start=Point.Empty;uint blend=0x01ff0000;
        if(!Win.UpdateLayeredWindow(Handle,IntPtr.Zero,ref pos,ref sz,dc,ref start,0,ref blend,2))
            throw new Win32Exception(Marshal.GetLastWin32Error());
    }
    protected override void OnMouseDown(MouseEventArgs e){
        if(e.Button==MouseButtons.Right){a.Undo();return;}
        if(e.Button!=MouseButtons.Left||!a.pen||dragging)return;
        Capture=true;dragging=true;
        var stroke=new Stroke{ColorId=a.colorId,Width=a.WidthOfPen};
        stroke.Points.Add(e.Location);a.strokes.Add(stroke);
        dirty=true;
    }
    protected override void OnMouseMove(MouseEventArgs e){
        if(!dragging||a.strokes.Count==0)return;
        var pts=a.strokes.Last().Points;
        if(pts.Last()!=e.Location){pts.Add(e.Location);dirty=true;}
    }
    protected override void OnMouseUp(MouseEventArgs e){
        if(e.Button==MouseButtons.Left && dragging){OnMouseMove(e);Finish();}
    }
    protected override void OnMouseCaptureChanged(EventArgs e){
        base.OnMouseCaptureChanged(e);
        if(dragging&&!Capture)Finish();
    }
    public void Finish(){
        if(!dragging)return;
        dragging=false;Capture=false;
        RefreshGlass();a.Snap(true);
    }
    public void Cancel(){dragging=false;Capture=false;}
    protected override void Dispose(bool disposing){
        if(disposing){ticks.Dispose();bitmap?.Dispose();bitmap=null;}
        if(dc!=IntPtr.Zero){
            if(old!=IntPtr.Zero)Win.SelectObject(dc,old);
            if(bmp!=IntPtr.Zero)Win.DeleteObject(bmp);
            Win.DeleteDC(dc);dc=IntPtr.Zero;
        }
        base.Dispose(disposing);
    }
}
sealed class Bar:Floating {
    readonly Ink a;
    readonly float zoom;
    readonly Font small=new Font("Microsoft YaHei UI",12,FontStyle.Bold,GraphicsUnit.Pixel);
    readonly ToolTip hints=new ToolTip{InitialDelay=260,ReshowDelay=100};
    readonly string[] tips={"切换画笔或鼠标  Ctrl+Alt+M","笔画粗细  Ctrl+Alt+W","撤销  Ctrl+Alt+Z","清空  Ctrl+Alt+X","复制标注截图  Ctrl+Alt+S","停止共享  Esc"};
    Point offset;bool moving;int hover=-1;
    public Bar(Ink host,Rectangle visible){
        a=host;zoom=Math.Min(a.scale,visible.Width/610f);DoubleBuffered=true;
        BackColor=Color.FromArgb(25,28,37);Cursor=Cursors.Hand;
        Size=new Size((int)(594*zoom),(int)(52*zoom));
        Location=new Point(visible.Left+(visible.Width-Width)/2,visible.Bottom-Height-(int)(22*zoom));
        using(var path=new GraphicsPath()){
            float d=30*zoom;
            path.AddArc(0,0,d,d,180,90);path.AddArc(Width-d,0,d,d,270,90);path.AddArc(Width-d,Height-d,d,d,0,90);path.AddArc(0,Height-d,d,d,90,90);path.CloseFigure();Region=new Region(path);
        }
    }
    int Hit(int px){
        float x=px/zoom;
        if(x<96)return -1;
        if(x<148)return 0;
        if(x<356)return 6+(int)((x-148)/26);
        return Math.Min(5,1+(int)((x-356)/47));
    }
    protected override void OnMouseDown(MouseEventArgs e){
        int t=Hit(e.X);
        if(t==-1){offset=e.Location;moving=true;Capture=true;return;}
        if(t>=6)a.SelectColor(t-6);
        else a.Action(new[]{5,6,2,3,4,7}[t]);
    }
    protected override void OnMouseUp(MouseEventArgs e){moving=false;Capture=false;}
    protected override void OnMouseMove(MouseEventArgs e){
        if(moving){
            Point p=Cursor.Position;var r=a.area;
            Location=new Point(Math.Min(r.Right-Width,Math.Max(r.Left,p.X-offset.X)),Math.Min(r.Bottom-Height,Math.Max(r.Top,p.Y-offset.Y)));return;
        }
        int t=Hit(e.X);
        if(hover==t)return;
        hover=t;Cursor=t<0?Cursors.SizeAll:Cursors.Hand;
        hints.SetToolTip(this,t<0?"拖动工具栏":t>=6?Stroke.Names[t-6]+"色  Ctrl+Alt+C":tips[t]);
        Invalidate();
    }
    protected override void OnMouseLeave(EventArgs e){hover=-1;Invalidate();}
    protected override void OnPaint(PaintEventArgs e){
        var g=e.Graphics;g.ScaleTransform(zoom,zoom);g.SmoothingMode=SmoothingMode.AntiAlias;
        using(var white=new SolidBrush(Color.White))
        using(var mint=new SolidBrush(Color.FromArgb(84,225,186)))
        using(var sf=new StringFormat{Alignment=StringAlignment.Center,LineAlignment=StringAlignment.Center}){
            g.DrawString("≡",small,Brushes.Silver,17,25,sf);
            g.FillEllipse(Channel.Broken?Brushes.Orange:mint,30,22,8,8);
            g.DrawString(a.StatusText,small,white,65,25,sf);
            for(int i=0;i<8;i++){
                float x=161+26*i;int r=hover==i+6?9:7;
                using(var b=new SolidBrush(Stroke.Palette[i]))g.FillEllipse(b,x-r,26-r,r*2,r*2);
                if(i==a.colorId)using(var p=new Pen(Stroke.Palette[i],1.6f))g.DrawEllipse(p,x-10.5f,15.5f,21,21);
            }
            string[] labels={a.pen?"画笔":"鼠标",new[]{"细","中","粗"}[a.weight],"撤销","清空","复制","结束"};
            for(int i=0;i<labels.Length;i++){
                int x=i==0?122:379+47*(i-1);
                if(hover==i)g.FillRectangle(Brushes.DarkSlateGray,x-21,8,42,36);
                g.DrawString(labels[i],small,i==0?mint:i==5?Brushes.LightSalmon:white,x,25,sf);
            }
        }
    }
    protected override void Dispose(bool disposing){if(disposing){small.Dispose();hints.Dispose();}base.Dispose(disposing);}
}
