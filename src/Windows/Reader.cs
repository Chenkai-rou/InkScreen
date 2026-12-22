using System;
using System.IO;
using System.Text;
using System.Threading;
using System.Diagnostics;
using System.Web.Script.Serialization;
using Map=System.Collections.Generic.Dictionary<string,object>;
class Reader {
    static readonly JavaScriptSerializer json=new JavaScriptSerializer {MaxJsonLength=32000000,RecursionLimit=32};
    static object field(Map map,string key) {object o; return map!=null && map.TryGetValue(key,out o) ? o : null;}
    static Frame Get(string mode){
        if(mode=="next"){
            var token=Channel.Fetch(0).Note.Split('#');
            if(token.Length!=3) return new Frame(Channel.Offline);
            var sw=Stopwatch.StartNew();
            while(sw.ElapsedMilliseconds<8000){
                Thread.Sleep(155);
                var now=Channel.Fetch(0).Note.Split('#');
                if(now.Length!=3||now[1]!=token[1]) return new Frame("共享已停止。");
                if(now[2]!=token[2]) return Channel.Fetch(2);
            }
            return new Frame("8 秒内无新笔迹。");
        }
        int n=mode=="live"?1:mode=="marked"?2:0;
        Frame f=Channel.Fetch(n);
        for(int i=0;i<6 && f.Note.StartsWith("画面更新中");i++){Thread.Sleep(90);f=Channel.Fetch(n);}
        return f;
    }
    static object Call(Map q){
        var p=field(q,"params") as Map;
        switch(field(q,"method") as string) {
            case "initialize":return new {protocolVersion=field(p,"protocolVersion") as string??"2024-11-05",capabilities=new {tools=new {}},serverInfo=new {name="ink-screen",version="1.1.0"}};
            case "ping":return new {};
            case "resources/list":return new {resources=new object[0]};
            case "prompts/list":return new {prompts=new object[0]};
            case "resources/templates/list":return new {resourceTemplates=new object[0]};
            case "tools/list":return new {tools=new[]{new {
                name="see_ink",description="读取用户当前共享的 InkScreen 可见屏幕与画笔。用户说看我刚画的、我圈的这里、看标注时使用。Only available during active sharing.",
                inputSchema=new {type="object",additionalProperties=false,properties=new {frame=new {type="string",@enum=new[]{"live","marked","status","next"},description="live 当前屏幕，marked 最近一次落笔，status 共享状态，next 用户要求跟看时等下一笔，最多 8 秒。"}}},
                annotations=new {readOnlyHint=true,destructiveHint=false,openWorldHint=false}
            }}};
            case "tools/call":
                var mode=field(field(p,"arguments") as Map,"frame") as string??"live";
                if(field(p,"name") as string!="see_ink"||Array.IndexOf(new[]{"live","marked","status","next"},mode)<0)throw new ArgumentException();
                var f=Get(mode);
                var parts=new System.Collections.Generic.List<object>{new {type="text",text=f.Note}};
                if(f.Data!=null) parts.Add(new{type="image",mimeType="image/jpeg",data=Convert.ToBase64String(f.Data)});
                return new {content=parts,isError=f.Data==null&&mode!="status"};
            default:return null;
        }
    }
    public static int Main(string[] args) {
        Console.SetIn(new StreamReader(Console.OpenStandardInput(),new UTF8Encoding(false)));
        Console.SetOut(new StreamWriter(Console.OpenStandardOutput(),new UTF8Encoding(false)){AutoFlush=true});
        if(Array.IndexOf(args,"--status")>=0){Console.WriteLine(Get("status").Note);return 0;}
        if(args.Length>1&&args[0]=="--read"){
            Frame f=Get(Array.IndexOf(args,"--marked")>=0?"marked":"live");Console.WriteLine(f.Note);
            if(f.Data==null)return 1;
            try{using(var fs=new FileStream(args[1],FileMode.CreateNew,FileAccess.Write)) fs.Write(f.Data,0,f.Data.Length);return 0;}
            catch{return 2;}
        }
        string line;
        while((line=Console.ReadLine())!=null){
            var res=new Map{{"jsonrpc","2.0"},{"id",null}};
            try {
                var req=json.Deserialize<Map>(line);
                if(req==null||!req.ContainsKey("id")) continue;
                res["id"]=req["id"]; var r=Call(req);
                if(r==null)res["error"]=new {code=-32601,message="Method not found"};
                else res["result"]=r;
            }catch{res["error"]=new {code=-32602,message="Invalid parameters"};}
            Console.WriteLine(json.Serialize(res));Console.Out.Flush();
        }
        return 0;
    }
}
