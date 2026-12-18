using System;
using System.IO;

using System.Diagnostics;
using System.Drawing;

using System.Text.RegularExpressions;
using System.Threading;

using System.Windows.Forms;
using Microsoft.Win32;

class Installer : Form {
    internal static readonly string[] Files = {"volleyball.exe","volleyball.pck","steam_api64.dll"};
    static readonly string[] Mods = {"solo.gd","challenge.gd"};
    [STAThread] static void Main() {
        using (var mutex = new Mutex(false, @"Local\JustVolleyballSoloPractice")) {
            try { if (!mutex.WaitOne(0)) return; } catch (AbandonedMutexException) {}
            Application.EnableVisualStyles();
            Application.Run(new Installer());
        }
    }
    internal static bool Valid(string dir) {
        return !String.IsNullOrEmpty(dir) && Array.TrueForAll(Files, f=>File.Exists(Path.Combine(dir,f)));
    }
    internal static string FindGame() {
        string steam = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Valve\Steam","SteamPath",null) as string;
        if (String.IsNullOrEmpty(steam)) return "";
        string vdf = Path.Combine(steam,"steamapps","libraryfolders.vdf");
        if (File.Exists(vdf)) foreach (Match m in Regex.Matches(File.ReadAllText(vdf), "\"path\"\\s+\"([^\"]+)\"")) {
            string dir = Path.Combine(m.Groups[1].Value.Replace(@"\\",@"\"),"steamapps","common","just volleyball");
            if (Valid(dir)) return dir;
        }
        string local = Path.Combine(steam,"steamapps","common","just volleyball");
        return Valid(local) ? local : "";
    }
    static void CheckPath(string file) {
        if ((File.Exists(file) || Directory.Exists(file)) && (File.GetAttributes(file) & FileAttributes.ReparsePoint)!=0)
            throw new IOException("リンク先への書き込みはできません。");
    }
    const string Marker = "; Just Volleyball SoloPractice v1";
    internal static void Apply(string root,bool remove) {
        if (!Valid(root)) throw new IOException("Steam 版のゲームフォルダーを選択してください。");
        string folder = Path.Combine(root,"SoloPractice");
        string cfg = Path.Combine(root,"override.cfg");
        CheckPath(root);
        CheckPath(folder);
        CheckPath(cfg);
        string expected = Marker+"\n[autoload]\nSoloPractice=\"*"+folder.Replace('\\','/')+"/solo.gd\"\n";
        bool installed = File.Exists(cfg);
        if (installed && !String.Equals(File.ReadAllText(cfg).Replace("\r\n","\n"),expected,StringComparison.OrdinalIgnoreCase))
            throw new IOException("別の設定があるため override.cfg は変更できません。");
        if (!installed && (remove || Directory.Exists(folder)))
            throw new IOException("未導入または既存の SoloPractice フォルダーがあります。");
        foreach (string file in Mods) CheckPath(Path.Combine(folder,file));
        if (remove) {
            foreach (string file in Mods) File.Delete(Path.Combine(folder,file));
            if (Directory.Exists(folder) && Directory.GetFileSystemEntries(folder).Length==0) Directory.Delete(folder);
            File.Delete(cfg);
            return;
        }
        Directory.CreateDirectory(folder);
        try {
            foreach (string file in Mods) {
                string dest = Path.Combine(folder,file);
                string temp = Path.Combine(folder,Path.GetRandomFileName());
                using (var input = typeof(Installer).Assembly.GetManifestResourceStream(file))
                using (var output = new FileStream(temp,FileMode.CreateNew)) input.CopyTo(output);
                if (File.Exists(dest)) File.Replace(temp,dest,null);
                else File.Move(temp,dest);
            }
            if (!installed) {
                using (var output = new StreamWriter(new FileStream(cfg,FileMode.CreateNew))) output.Write(expected);
            }
        } catch {
            if (!installed && !File.Exists(cfg)) {
                foreach (string file in Mods) File.Delete(Path.Combine(folder,file));
                if (Directory.GetFileSystemEntries(folder).Length==0) Directory.Delete(folder);
            }
            throw;
        }
    }

    readonly TextBox path = new TextBox {ReadOnly=true};
    Installer() {
        Text="Just Volleyball | ソロ練習 MOD";
        Font=new Font("Yu Gothic UI",10);
        AutoScaleMode=AutoScaleMode.Dpi;
        ClientSize=new Size(520,220);
        FormBorderStyle=FormBorderStyle.FixedDialog;
        MaximizeBox=false;
        StartPosition=FormStartPosition.CenterScreen;
        Add(new Label(),"ソロ練習を Steam 版に追加",20,14,480,32).Font=new Font(Font.FontFamily,15,FontStyle.Bold);
        Add(path,"",20,58,392,30);
        var browse=Add(new Button(),"参照…",420,55,80,32);
        Add(new Label(),"ゲームを閉じてから操作してください。導入後は Steam から起動し、\n「練習」→「ソロ練習 / 無制限」を選んでください。",20,98,480,52);
        var install=Add(new Button(),"インストール / 更新",20,155,253,44);
        install.BackColor=Color.FromArgb(18,92,137);
        install.ForeColor=Color.White;
        var remove=Add(new Button(),"アンインストール",285,155,215,44);
        browse.Click+=delegate {
            using(var dialog=new OpenFileDialog {Filter="Just Volleyball|volleyball.exe"})
                if(dialog.ShowDialog()==DialogResult.OK) path.Text=Path.GetDirectoryName(dialog.FileName);
        };
        install.Click+=delegate { Change(false); };
        remove.Click+=delegate { Change(true); };
        try {path.Text=FindGame();} catch(Exception ex) {MessageBox.Show(ex.Message);}
    }
    Control Add(Control c,string title,int x,int y,int w,int h) {
        c.Text=title; c.SetBounds(x,y,w,h); Controls.Add(c); return c;
    }
    void Change(bool remove) {
        try {
            if(Process.GetProcessesByName("volleyball").Length>0) throw new IOException("ゲームを終了してください。");
            if(remove && MessageBox.Show("自己ベストを残して MOD を削除しますか？",Text,MessageBoxButtons.YesNo)!=DialogResult.Yes) return;
            Apply(path.Text,remove);
            MessageBox.Show(remove ? "削除しました。" : "導入しました。Steam からゲームを起動してください。");
        } catch(Exception ex) {MessageBox.Show(ex.Message);}
    }
}
