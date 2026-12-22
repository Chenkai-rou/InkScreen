using System;
using System.IO;
using System.Text;
using System.Text.RegularExpressions;
using System.Linq;
using System.Windows.Forms;
using System.Web.Script.Serialization;
static class Setup{
    static readonly string dir=AppDomain.CurrentDomain.BaseDirectory;
    static readonly string index=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),"InkScreen","connections.txt");
    static readonly string command=Path.Combine(dir,"ink-reader.exe");
    static readonly string skill=Path.Combine(dir,"SKILL.md");
    static readonly UTF8Encoding utf8=new UTF8Encoding(false,true);
    static string Block=> "\r\n# InkScreen managed entry\r\n[mcp_servers.ink_screen]\r\ncommand = "+new JavaScriptSerializer().Serialize(command)+"\r\n# End InkScreen entry\r\n";
    internal static void Choose(){
        using(var pick=new FolderBrowserDialog{Description="选择包含 config.toml 的 Codex 配置目录",ShowNewFolderButton=false}){
            if(pick.ShowDialog()!=DialogResult.OK)return;
            if(!File.Exists(Path.Combine(pick.SelectedPath,"config.toml"))){MessageBox.Show("目录中没有 config.toml。","InkScreen");return;}
            Connect(false,pick.SelectedPath);
        }
    }
    internal static void Connect(bool silent,string target=null){
        try{
            string home=target??Environment.GetEnvironmentVariable("CODEX_HOME");
            if(String.IsNullOrWhiteSpace(home))home=Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.UserProfile),".codex");
            if(!Path.IsPathRooted(home))throw new IOException("配置目录需要使用绝对路径。");
            Directory.CreateDirectory(home);
            string cfg=Path.Combine(home,"config.toml");
            string file=Path.Combine(home,"skills","ink-screen","SKILL.md");
            var text=File.Exists(cfg)?File.ReadAllText(cfg,utf8):"";
            bool hasTool=Regex.IsMatch(text,"(?m)^\\s*\\[\\s*mcp_servers\\s*\\.\\s*['\\\"]?ink_screen['\\\"]?\\s*[.\\]]");
            if(hasTool&&!text.Contains(Block.Trim()))throw new IOException("已有同名工具，保留了原配置。请检查 Codex 的 ink_screen 设置。");
            Directory.CreateDirectory(Path.GetDirectoryName(file));
            Directory.CreateDirectory(Path.GetDirectoryName(index));
            string owner=File.Exists(file)?"keep":"owned";
            if(!File.Exists(index)||!File.ReadAllLines(index).Any(l=>l.EndsWith("|"+home,StringComparison.OrdinalIgnoreCase)))
                File.AppendAllText(index,owner+"|"+home+Environment.NewLine,utf8);
            if(!hasTool)File.AppendAllText(cfg,Block,utf8);
            if(!File.Exists(file))File.Copy(skill,file);
            if(!silent)MessageBox.Show("已配置 InkScreen。请完全退出并重新打开 Codex。","InkScreen");
        }catch(Exception ex){MessageBox.Show("自动连接未完成。"+ex.Message+"\n可从托盘菜单重新连接，或复制标注截图。","InkScreen");}
    }
    internal static void Remove(){
        if(!File.Exists(index))return;
        try{
            foreach(string line in File.ReadAllLines(index)){
                var parts=line.Split('|');
                if(parts.Length!=2||!Path.IsPathRooted(parts[1]))continue;
                string cfg=Path.Combine(parts[1],"config.toml");
                string file=Path.Combine(parts[1],"skills","ink-screen","SKILL.md");
                if(File.Exists(cfg)){
                    var text=File.ReadAllText(cfg,utf8);
                    int pos=text.IndexOf(Block,StringComparison.Ordinal);
                    if(pos>=0){
                        var tail=text.Substring(pos+Block.Length).TrimStart();
                        if(tail.Length==0||tail.StartsWith("[")){
                            var temp=cfg+"."+Guid.NewGuid().ToString("N")+".tmp";
                            File.WriteAllText(temp,text.Remove(pos,Block.Length),utf8);
                            try{File.Replace(temp,cfg,null);}finally{if(File.Exists(temp))File.Delete(temp);}
                        }
                    }
                }
                if(parts[0]=="owned"&&File.Exists(file)&&File.Exists(skill)&&File.ReadAllBytes(file).SequenceEqual(File.ReadAllBytes(skill))) File.Delete(file);
            }
            File.Delete(index);
        } catch(Exception){MessageBox.Show("保留了无法移除的配置，请在 Codex 中检查 ink_screen。","InkScreen");}
    }
}
