using System;
using System.IO;
class Check {
    static void Main(string[] args) {
        string temp = Path.Combine(Path.GetTempPath(),Guid.NewGuid().ToString());
        string source = Path.Combine(temp,"source"), root=Path.Combine(temp,"copy");
        Directory.CreateDirectory(source);
        foreach(string f in Launcher.Files) File.WriteAllText(Path.Combine(source,f),"mock");
        if(args.Length>0) {
            source=Launcher.FindGame();
            Console.WriteLine(source);
        }
        Launcher.Prepare(source,root);
        if(!File.ReadAllText(Path.Combine(root,"override.cfg")).Contains("[solo_practice]\ndedicated=true")) throw new Exception("dedicated picker");
        foreach(string f in new[]{"solo.gd","challenge.gd"})
            if(File.ReadAllText(Path.Combine(root,"SoloPractice",f))!=File.ReadAllText(Path.Combine("mod",f))) throw new Exception(f);
        if(args.Length==0) File.AppendAllText(Path.Combine(source,"volleyball.pck"),"update");
        Launcher.Prepare(source,root);
        foreach(string f in Launcher.Files)
            if(new FileInfo(Path.Combine(root,f)).Length!=new FileInfo(Path.Combine(source,f)).Length) throw new Exception(f);
        Launcher.Remove(root,false);
        if(Directory.Exists(root) || !Launcher.Valid(source)) throw new Exception("cleanup");
        string cfg=Path.Combine(temp,"override.cfg");
        File.WriteAllText(cfg,"unrelated");
        try {Launcher.Remove(temp,true); throw new Exception("foreign config");} catch(IOException) {}
        if(!File.Exists(cfg)) throw new Exception();
        Directory.Delete(temp,true);
        Console.WriteLine("Launcher OK");
    }
}
