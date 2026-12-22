using System;
using System.IO;
using System.IO.Pipes;
using System.Diagnostics;
using System.Threading;
using System.Text;
using System.Security.Principal;
using System.Security.AccessControl;
using System.Reflection;
[assembly: AssemblyVersion("1.1.0.0")]
[assembly: AssemblyProduct("InkScreen")]
[assembly: AssemblyCompany("InkScreen")]
[assembly: AssemblyDescription("InkScreen · 屏幕画笔")]
internal class Frame {
    public string Note;
    public byte[] Data;
    public DateTime Time;
    public Frame(string note,byte[] data=null) { Note=note; Data=data; Time=DateTime.UtcNow; }
}
internal static class Channel {
    internal static string PipeName = "InkScreen.1."+WindowsIdentity.GetCurrent().User.Value+"."+Process.GetCurrentProcess().SessionId;
    internal const string Offline="未共享。打开 InkScreen，把鼠标移至目标屏幕，按 Ctrl + Alt + D 开启。";
    internal static volatile bool Broken;
    internal static void Serve(Func<int,Frame> provide) {
        var th=new Thread(()=> {
            var security=new PipeSecurity();
            security.SetAccessRuleProtection(true,false);
            security.AddAccessRule(new PipeAccessRule(WindowsIdentity.GetCurrent().User,PipeAccessRights.FullControl,AccessControlType.Allow));
            security.AddAccessRule(new PipeAccessRule(new SecurityIdentifier(WellKnownSidType.NetworkSid,null),PipeAccessRights.FullControl,AccessControlType.Deny));
            for(;;) {
                try {
                    using(var server=new NamedPipeServerStream(PipeName,PipeDirection.InOut,1,PipeTransmissionMode.Byte,PipeOptions.Asynchronous,4096,65536,security)) {
                        Broken=false;
                        server.WaitForConnection();
                        using(var timer=new Timer(_=>server.Dispose(),null,4200,Timeout.Infinite)) {
                            int mode=server.ReadByte();
                            if(mode<0||mode>2) continue;
                            Frame f=provide(mode)??new Frame(Offline);
                            using(var w=new BinaryWriter(server,Encoding.UTF8,true)) {
                                w.Write(f.Note);w.Write(f.Data?.Length??0);
                                if(f.Data!=null) w.Write(f.Data);
                                w.Flush();
                            }
                        }
                    }
                } catch(ObjectDisposedException){} catch(IOException){Thread.Sleep(30);} catch(Exception){Broken=true;Thread.Sleep(1000);}
            }
        });
        th.IsBackground=true;th.Start();
    }
    internal static Frame Fetch(int mode) {
        try {
            using(var p=new NamedPipeClientStream(".",PipeName,PipeDirection.InOut,PipeOptions.Asynchronous,TokenImpersonationLevel.Identification)) {
                p.Connect(450);
                using(var timer=new Timer(_=>p.Dispose(),null,3500,Timeout.Infinite)) {
                    p.WriteByte((byte)mode);p.Flush();
                    using(var r=new BinaryReader(p,Encoding.UTF8,true)) {
                        string note=r.ReadString();int length=r.ReadInt32();
                        if(length==0) return new Frame(note);
                        if(length<4||length>20000000) return new Frame(Offline);
                        byte[] data=r.ReadBytes(length);
                        if(data.Length!=length||data[0]!=255||data[1]!=216) return new Frame(Offline);
                        return new Frame(note,data);
                    }
                }
            }
        } catch(Exception){return new Frame(Offline);}
    }
}
