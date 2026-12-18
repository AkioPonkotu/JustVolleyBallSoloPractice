using System;
using System.IO;
class Check {
    static void Main() {
        string root = Path.Combine(Path.GetTempPath(),Guid.NewGuid().ToString());
        Directory.CreateDirectory(root);
        try {
            foreach(string f in Installer.Files) File.WriteAllText(Path.Combine(root,f),"mock");
            string cfg=Path.Combine(root,"override.cfg");
            Installer.Apply(root,false);
            Installer.Apply(root,false);
            if(!File.ReadAllText(cfg).Contains("SoloPractice/solo.gd")) throw new Exception("autoload");
            foreach(string f in new[]{"solo.gd","challenge.gd"})
                if(File.ReadAllText(Path.Combine(root,"SoloPractice",f))!=File.ReadAllText(Path.Combine("mod",f))) throw new Exception(f);
            Installer.Apply(root,true);
            if(File.Exists(cfg) || Directory.Exists(Path.Combine(root,"SoloPractice"))) throw new Exception("cleanup");
            File.WriteAllText(cfg,"unrelated");
            foreach(bool remove in new[]{false,true}) {
                try {Installer.Apply(root,remove); throw new Exception("foreign config");} catch(IOException) {}
                if(File.ReadAllText(cfg)!="unrelated") throw new Exception();
            }
            foreach(string f in Installer.Files)
                if(File.ReadAllText(Path.Combine(root,f))!="mock") throw new Exception(f);
        } finally {Directory.Delete(root,true);}
        Console.WriteLine("Installer OK");
    }
}
